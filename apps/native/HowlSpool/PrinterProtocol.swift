//
//  PrinterProtocol.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation

struct PrintOptions: Equatable, Sendable {
    // Only slow the Mac's transmission. The printer's motor and heat settings stay fixed.
    enum Pacing: Int, CaseIterable, Sendable {
        case normal = 14, slower = 20, slowest = 28

        var interval: Duration { .milliseconds(rawValue) }
    }

    enum Feed: Int, CaseIterable, Sendable {
        case short = 64, medium = 80, standard = 96
    }

    var pacing: Pacing = .normal
    var feed: Feed = .standard

    func lengthInMillimeters(contentRows: Int) -> Double {
        PrinterProtocol.millimeters(forDots: contentRows + feed.rawValue)
    }
}

enum PrinterProtocol {
    static let width = 384
    static let bytesPerRow = width / 8
    static let tearRows = PrintOptions.Feed.standard.rawValue
    static let maxContentRows = 448
    static let maxFrameLength = bytesPerRow + 8
    static let statusQuery = request(0xA3, [0])
    static let deviceInfoQuery = request(0xA8, [0])

    static func millimeters(forDots count: Int) -> Double {
        Double(count) * 25.4 / 200
    }

    enum Reply: Equatable {
        case status(flags: UInt8)
        case flow(paused: Bool)
        case deviceVersion(String)
    }

    enum ProtocolError: LocalizedError {
        case invalidRows
        case invalidReply

        var errorDescription: String? {
            switch self {
            case .invalidRows: "The print must contain 1–\(PrinterProtocol.maxContentRows) rows of \(PrinterProtocol.width) dots."
            case .invalidReply: "The printer returned an invalid or unsupported reply."
            }
        }
    }

    struct ReplyBuffer {
        private var bytes: [UInt8] = []
        var hasPartialReply: Bool { !bytes.isEmpty }

        mutating func append(_ chunk: Data) throws -> [Reply] {
            guard bytes.count + chunk.count <= 512 else { throw ProtocolError.invalidReply }
            bytes.append(contentsOf: chunk)
            var replies: [Reply] = []
            while bytes.count >= 6 {
                guard bytes[0] == 0x51, bytes[1] == 0x78, bytes[3] == 1, bytes[5] == 0 else {
                    throw ProtocolError.invalidReply
                }
                let command = bytes[2]
                let count = Int(bytes[4])
                guard (command == 0xA3 && count == 3) || (command == 0xAE && count == 1)
                    || (command == 0xA8 && count == 10) else {
                    throw ProtocolError.invalidReply
                }
                let end = 6 + count
                guard bytes.count >= end + 2 else { break }
                guard bytes[end] == crc(Data(bytes[6..<end])), bytes[end + 1] == 0xFF else {
                    throw ProtocolError.invalidReply
                }
                switch command {
                case 0xA3: replies.append(.status(flags: bytes[6]))
                case 0xAE: replies.append(.flow(paused: bytes[6] != 0))
                default:
                    // This CTP500TL puts three opaque bytes before its seven-character version.
                    guard let version = String(bytes: bytes[9..<end], encoding: .ascii),
                          version.wholeMatch(of: /[0-9]\.[0-9]\.[0-9]{2}[A-Za-z]/) != nil else {
                        throw ProtocolError.invalidReply
                    }
                    replies.append(.deviceVersion(version))
                }
                bytes.removeFirst(end + 2)
            }
            return replies
        }
    }

    static func jobFrames(rows: [Data], options: PrintOptions = PrintOptions()) throws -> [Data] {
        guard !rows.isEmpty, rows.count <= maxContentRows, rows.allSatisfy({ $0.count == bytesPerRow }) else {
            throw ProtocolError.invalidRows
        }
        let feed = request(0xA2, Data(count: bytesPerRow))
        return [
            request(0xA4, [0x33]),
            request(0xAF, [0xB0, 0x36]),
            request(0xBE, [0]),
            request(0xBD, [0x14])
        ] + rows.map { request(0xA2, $0) } + Array(repeating: feed, count: options.feed.rawValue) + [
            request(0xBD, [0]),
            statusQuery
        ]
    }

    static func crc(_ payload: Data) -> UInt8 {
        var value: UInt8 = 0
        for byte in payload {
            value ^= byte
            for _ in 0..<8 {
                let highBit = value & 0x80 != 0
                value <<= 1
                if highBit { value ^= 0x07 }
            }
        }
        return value
    }

    private static func request(_ command: UInt8, _ payload: [UInt8]) -> Data {
        request(command, Data(payload))
    }

    private static func request(_ command: UInt8, _ payload: Data) -> Data {
        Data([0x51, 0x78, command, 0, UInt8(payload.count), 0]) + payload + Data([crc(payload), 0xFF])
    }
}
