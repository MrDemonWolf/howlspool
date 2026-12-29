//
//  PrinterProtocolTests.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Testing
@testable import HowlSpool

@Suite("CTP500TL protocol")
struct PrinterProtocolTests {
    private final class FixtureBundle: NSObject {}
    private let ready = Data([0x51, 0x78, 0xA3, 0x01, 3, 0, 0, 0, 0, 0, 0xFF])
    private let fault = Data([0x51, 0x78, 0xA3, 0x01, 3, 0, 4, 0, 0, 0xAB, 0xFF])

    @Test func scanSignalOmitsCoreBluetoothUnavailableReading() {
        let id = UUID()
        #expect(PrinterDevice(id: id, name: "Mini Printer", scanRSSI: -64).scanSignalDBm == -64)
        #expect(PrinterDevice(id: id, name: "Mini Printer", scanRSSI: 127).scanSignalDBm == nil)
        #expect(PrinterDevice(id: id, name: "Mini Printer").scanSignalDBm == nil)
    }

    private func versionReply(_ text: String = "1.2.34A") -> Data {
        let payload = Data([0, 1, 2]) + Data(text.utf8)
        return Data([0x51, 0x78, 0xA8, 1, UInt8(payload.count), 0]) + payload
            + Data([PrinterProtocol.crc(payload), 0xFF])
    }

    @Test func deviceVersionIsSeparateFromPrintStatus() throws {
        #expect(PrinterProtocol.deviceInfoQuery == Data([0x51, 0x78, 0xA8, 0, 1, 0, 0, 0, 0xFF]))
        let reply = versionReply()
        for split in 1..<reply.count {
            var buffer = PrinterProtocol.ReplyBuffer()
            #expect(try buffer.append(reply.prefix(split)).isEmpty)
            #expect(try buffer.append(reply.dropFirst(split)) == [.deviceVersion("1.2.34A")])
            #expect(!buffer.hasPartialReply)
        }
        var job = try printJob()
        #expect(!job.frames.contains(PrinterProtocol.deviceInfoQuery))
        #expect(throws: PrinterProtocol.ProtocolError.self) {
            try job.receive(ready + reply, expectingStatus: true)
        }
    }

    @Test func rejectsMalformedDeviceInfo() {
        var corrupt = versionReply()
        corrupt[9] ^= 1
        for packet in [corrupt, versionReply("1.2.34"), versionReply("1.2.34\n"), versionReply("1234567")] {
            var buffer = PrinterProtocol.ReplyBuffer()
            #expect(throws: PrinterProtocol.ProtocolError.self) { try buffer.append(packet) }
        }
    }

    @Test func checkedInTestStripProducesTheKnownJob() throws {
        let url = try #require(Bundle(for: FixtureBundle.self).url(forResource: "hello-world", withExtension: "png"))
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        try #require(image.width == 384 && image.height == 64)
        let pixels = try grayPixels(in: image)
        #expect(pixels.filter { $0 == 0 }.count == 4_182)

        let rows = (0..<image.height).map { y in
            var row = Data(repeating: 0, count: 48)
            for x in 0..<384 where pixels[y * 384 + x] == 0 {
                row[x / 8] |= 1 << (x % 8)
            }
            return row
        }
        let frames = try PrinterProtocol.jobFrames(rows: rows)
        #expect(frames.count == 166)
        let wire = Data(frames.joined())
        #expect(wire.count == 9_015)
        let digest = SHA256.hash(data: wire).map { String(format: "%02x", $0) }.joined()
        #expect(digest == "6512cd8b11e425980c2205b93a491e7ce515eb6c4f092f748e8068234e329571")
    }

    @Test func rowExtremesAndPaperFeedStayInWireOrder() throws {
        var left = Data(repeating: 0, count: 48)
        left[0] = 0x01
        var right = Data(repeating: 0, count: 48)
        right[47] = 0x80
        let blank = Data(repeating: 0, count: 48)
        let frames = try PrinterProtocol.jobFrames(rows: [left, right, blank])
        try #require(frames.count == 4 + 3 + 96 + 2)
        let rowHeader = Data([0x51, 0x78, 0xA2, 0x00, 0x30, 0x00])
        #expect(frames[4] == rowHeader + left + Data([0x08, 0xFF]))
        #expect(frames[5] == rowHeader + right + Data([0x89, 0xFF]))
        let feed = rowHeader + blank + Data([0x00, 0xFF])
        #expect(frames[6..<(frames.count - 2)].allSatisfy { $0 == feed })
        #expect(frames[frames.count - 2] == Data([0x51, 0x78, 0xBD, 0, 1, 0, 0, 0, 0xFF]))
        #expect(frames.last == PrinterProtocol.statusQuery)
        #expect(PrinterProtocol.statusQuery == Data([0x51, 0x78, 0xA3, 0, 1, 0, 0, 0, 0xFF]))
        #expect(PrinterProtocol.crc(Data("123456789".utf8)) == 0xF4)
    }

    @Test func rejectsMissingWrongWidthOrOversizeRowsBeforeSending() {
        let valid = Data(repeating: 0x01, count: 48)
        #expect(throws: (any Error).self) { try PrinterProtocol.jobFrames(rows: []) }
        #expect(throws: (any Error).self) { try PrinterProtocol.jobFrames(rows: [valid, Data(valid.dropLast())]) }
        #expect(throws: (any Error).self) {
            try PrinterProtocol.jobFrames(rows: Array(repeating: valid, count: PrinterProtocol.maxContentRows + 1))
        }
    }

    @Test(arguments: PrintOptions.Pacing.allCases, PrintOptions.Feed.allCases)
    func optionsOnlyChangeTimingAndBlankFeed(_ pacing: PrintOptions.Pacing, _ feed: PrintOptions.Feed) throws {
        let rows = [Data(repeating: 0x01, count: 48), Data(repeating: 0x80, count: 48)]
        let options = PrintOptions(pacing: pacing, feed: feed)
        let frames = try PrinterProtocol.jobFrames(rows: rows, options: options)
        let standard = try PrinterProtocol.jobFrames(rows: rows)
        #expect(pacing.interval == .milliseconds(pacing.rawValue))
        #expect(pacing.interval >= .milliseconds(14))
        #expect((1...96).contains(feed.rawValue))
        #expect(frames.prefix(6) == standard.prefix(6))
        #expect(frames.suffix(2) == standard.suffix(2))
        let blank = Data([0x51, 0x78, 0xA2, 0x00, 0x30, 0x00]) + Data(count: 49) + Data([0xFF])
        let feedFrames = frames.dropFirst(6).dropLast(2)
        #expect(feedFrames.count == feed.rawValue)
        #expect(feedFrames.allSatisfy { $0 == blank })
        let measured = options.lengthInMillimeters(contentRows: rows.count)
        #expect(abs(measured - Double(rows.count + feedFrames.count) * 0.127) < 0.0001)
    }

    private func printJob() throws -> PrinterController.Job {
        let frames = try PrinterProtocol.jobFrames(rows: [Data(count: 48)])
        return PrinterController.Job(target: UUID(), frames: frames, pace: .milliseconds(14))
    }

    @Test func recoveryRequiresAnUnsentJobAndClearsStaleReplies() throws {
        var job = try printJob()
        #expect(try job.receive(ready.prefix(3), expectingStatus: true) == nil)
        #expect(job.retryDiscovery() == true)
        #expect(job.retryDiscovery() == false)
        #expect(try job.receive(ready, expectingStatus: true) == 0)
        #expect(job.interrupted("Lost link.", missingStatus: true) == .failed("Lost link."))
        var started = try printJob()
        started.index = 1
        #expect(started.retryDiscovery() == false)
        #expect(started.finalStatusProbe() == nil)
        #expect(started.interrupted("Lost link.", missingStatus: true) ==
            .checkPaper("Lost link. Check the paper before printing again."))
    }

    @Test func finalSilencePermitsOneQueryAndNoResend() throws {
        var job = try printJob()
        job.index = job.frames.count
        job.paused = true
        #expect(job.finalStatusProbe() == nil)
        job.paused = false
        #expect(job.finalStatusProbe() == PrinterProtocol.statusQuery)
        #expect(job.finalStatusProbe() == nil)
        #expect(job.retryDiscovery() == false)
        #expect(job.index == job.frames.count)
        #expect(job.interrupted("Lost link.", missingStatus: true) ==
            .checkPaper("Sent, status unconfirmed. Check the paper before printing again."))
        #expect(job.interrupted("Fault.", missingStatus: false) ==
            .checkPaper("Fault. Check the paper before printing again."))
    }

    @Test func dryCheckAndPartialFinalReplyNeverSendExtraFrames() throws {
        var check = PrinterController.Job(target: UUID(), frames: [], pace: .zero)
        #expect(check.isCheck)
        #expect(try check.receive(ready, expectingStatus: true) == 0)
        #expect(check.finalStatusProbe() == nil)
        var job = try printJob()
        job.index = job.frames.count
        #expect(try job.receive(ready.prefix(7), expectingStatus: true) == nil)
        #expect(job.finalStatusProbe() == nil)
        #expect(try job.receive(ready.dropFirst(7), expectingStatus: true) == 0)
    }

    @Test func aDelayedReplyCannotHideAPrinterFault() throws {
        var job = try printJob()
        #expect(throws: PrinterProtocol.ProtocolError.self) {
            try job.receive(ready + ready, expectingStatus: true)
        }
        var waiting = try printJob()
        waiting.index = waiting.frames.count
        try #require(waiting.finalStatusProbe() != nil)
        var success = waiting
        var firstFault = waiting
        #expect(try success.receive(ready + ready, expectingStatus: true) == 0)
        #expect(try firstFault.receive(fault + ready, expectingStatus: true) == 4)
        #expect(try waiting.receive(ready + fault.prefix(5), expectingStatus: true) == nil)
        #expect(try waiting.receive(fault.dropFirst(5), expectingStatus: true) == 4)
    }

    @Test func separateRecheckNotificationsPreserveTheFinalFault() throws {
        var job = try printJob()
        job.index = job.frames.count
        try #require(job.finalStatusProbe() != nil)
        #expect(try job.receive(ready, expectingStatus: true) == nil)
        #expect(job.resultAtDeadline == .sent)
        #expect(job.interrupted("Sending stopped.", missingStatus: true) ==
            .checkPaper("Sent, status unconfirmed. Check the paper before printing again."))
        var secondReady = job
        #expect(try secondReady.receive(ready, expectingStatus: true) == 0)
        #expect(try job.receive(fault.prefix(6), expectingStatus: true) == nil)
        #expect(job.resultAtDeadline ==
            .checkPaper("Sent, status unconfirmed. Check the paper before printing again."))
        #expect(try job.receive(fault.dropFirst(6), expectingStatus: true) == 4)
    }

    @MainActor @Test func pendingPaperCheckSurvivesRelaunchUntilAcknowledged() throws {
        let suite = "HowlSpoolTests.\(UUID())"
        let preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        preferences.set(UUID().uuidString, forKey: "printer.identifier")
        preferences.set(true, forKey: "printer.needsPaperCheck")

        let restored = PrinterController(preferences: preferences)
        #expect(restored.canPrint)
        guard case .checkPaper = restored.lastResult else {
            Issue.record("Expected a paper check when reopening after an interrupted print.")
            return
        }
        let warning = restored.lastResult
        let sample = try LayoutRenderer.testPrint()
        // Invalid rows cannot activate Bluetooth, even if the paper-check guard regresses.
        let invalid = LayoutRaster(image: sample.image, rows: [], warnings: [], transcript: "")
        restored.print(PrintReview(title: "Test Print", raster: invalid), options: PrintOptions())
        #expect(restored.lastResult == warning)
        #expect(restored.lastPrintReview == nil)
        restored.select(nil)
        let reopened = PrinterController(preferences: preferences)
        #expect(reopened.lastResult == warning)
        reopened.acknowledgeResult()
        #expect(PrinterController(preferences: preferences).lastResult == nil)
    }

    @Test func aSplitPauseBlocksRowsUntilTheWholeResumeArrives() throws {
        var job = try printJob()
        let pause = Data([0x51, 0x78, 0xAE, 1, 1, 0, 0x10, 0x70, 0xFF])
        let resume = Data([0x51, 0x78, 0xAE, 1, 1, 0, 0, 0, 0xFF])
        #expect(job.canWrite)
        for chunk in [pause.prefix(2), pause.dropFirst(2), resume.prefix(8)] {
            #expect(try job.receive(chunk, expectingStatus: false) == nil)
            #expect(!job.canWrite)
        }
        #expect(try job.receive(resume.dropFirst(8), expectingStatus: false) == nil)
        #expect(job.canWrite)
        #expect(try job.receive(ready.prefix(3), expectingStatus: false) == nil)
        #expect(!job.canWrite)
        #expect(throws: PrinterProtocol.ProtocolError.self) {
            try job.receive(ready.dropFirst(3), expectingStatus: false)
        }
    }

    @Test(arguments: [1, 5, 8, 10])
    func decodesFragmentedAndCoalescedNotifications(splitAt index: Int) throws {
        let pause = Data([0x51, 0x78, 0xAE, 0x01, 1, 0, 0x10, 0x70, 0xFF])
        let resume = Data([0x51, 0x78, 0xAE, 0x01, 1, 0, 0, 0, 0xFF])
        var buffer = PrinterProtocol.ReplyBuffer()
        #expect(try buffer.append(ready.prefix(index)).isEmpty)
        let replies = try buffer.append(ready.dropFirst(index) + pause + resume + fault)
        #expect(replies == [.status(flags: 0), .flow(paused: true), .flow(paused: false), .status(flags: 4)])
    }

    private struct Corruption: Sendable, CustomTestStringConvertible {
        let name: String
        let offset: Int
        let value: UInt8
        var testDescription: String { name }
    }

    @Test(arguments: [
        Corruption(name: "header", offset: 0, value: 0x50),
        Corruption(name: "unknown command", offset: 2, value: 0xA2),
        Corruption(name: "request direction", offset: 3, value: 0),
        Corruption(name: "wrong status length", offset: 4, value: 1),
        Corruption(name: "oversize length", offset: 5, value: 0xFF),
        Corruption(name: "CRC", offset: 9, value: 0x07),
        Corruption(name: "missing trailer", offset: 10, value: 0),
    ])
    private func rejectsMalformedReply(_ corruption: Corruption) {
        var reply = Data([0x51, 0x78, 0xA3, 0x01, 3, 0, 0, 0, 0, 0, 0xFF])
        reply[corruption.offset] = corruption.value
        var buffer = PrinterProtocol.ReplyBuffer()
        #expect(throws: (any Error).self) { try buffer.append(reply) }
    }
}

func grayPixels(in image: CGImage) throws -> Data {
    let space = CGColorSpaceCreateDeviceGray()
    let context = try #require(CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
        space: space, bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return Data(bytes: try #require(context.data), count: image.width * image.height)
}
