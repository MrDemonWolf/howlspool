//
//  PrinterController.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import CoreBluetooth
import Foundation
import Observation

struct PrinterDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
    let scanSignalDBm: Int?

    init(id: UUID, name: String, scanRSSI: Int? = nil) {
        self.id = id
        self.name = name
        // Core Bluetooth reserves 127 for an unavailable scan reading.
        scanSignalDBm = scanRSSI == 127 ? nil : scanRSSI
    }
}

enum PrinterResult: Equatable {
    case sent
    case failed(String)
    case checkPaper(String)

    var message: String {
        switch self {
        case .sent: "Sent. Check the paper to confirm the result."
        case .failed(let message), .checkPaper(let message): message
        }
    }
}

@MainActor
@Observable
final class PrinterController: NSObject {
    private(set) var devices: [PrinterDevice] = []
    private(set) var selectedID: UUID?
    private(set) var status = "Scan for your printer to get started."
    private(set) var lastSuccessfulCheck: (date: Date, version: String?)?
    private(set) var lastResult: PrinterResult?
    private(set) var lastPrintReview: PrintReview?
    private(set) var bluetoothUnavailable = false

    var resultMessage: String? { lastResult?.message }
    var isIdle: Bool { stage == .idle }
    var isScanning: Bool { stage == .startingScan || stage == .scanning }
    private var isActive: Bool { !isIdle && stage != .disconnecting && !isScanning }
    var isChecking: Bool { isActive && job?.isCheck == true }
    var isPrinting: Bool { isActive && !isChecking }
    var awaitingStatus: Bool { stage == .finalReply }
    var canPrint: Bool { selectedID != nil && isIdle && !bluetoothUnavailable }
    var selectedDevice: PrinterDevice? { devices.first { $0.id == selectedID } }
    private var idleMessage: String {
        selectedID == nil ? "Scan for your printer to get started." : "Printer saved. Ready to connect when you print."
    }

    private enum Stage {
        case idle, startingScan, scanning, startingPrint, locating, connecting, services
        case characteristics, subscribing, preflightWrite, preflightReply, deviceInfo, writing, finalReply, disconnecting
    }

    struct Job {
        let id = UUID()
        let target: UUID
        let frames: [Data]
        let pace: Duration
        var index = 0
        var paused = false
        var replies = PrinterProtocol.ReplyBuffer()
        var isCheck: Bool { frames.isEmpty }
        var canWrite: Bool { !paused && !replies.hasPartialReply }
        private(set) var rediscovered = false
        private(set) var rechecked = false
        private(set) var statusCount = 0
        private(set) var bufferedStatus: UInt8?

        mutating func retryDiscovery() -> Bool {
            guard index == 0, !rediscovered else { return false }
            rediscovered = true
            replies = PrinterProtocol.ReplyBuffer()
            statusCount = 0
            bufferedStatus = nil
            paused = false
            return true
        }

        mutating func finalStatusProbe() -> Data? {
            guard !isCheck, index == frames.count, canWrite, !rechecked else { return nil }
            rechecked = true
            return PrinterProtocol.statusQuery
        }

        mutating func receive(_ data: Data, expectingStatus: Bool) throws -> UInt8? {
            for reply in try replies.append(data) {
                switch reply {
                case .deviceVersion:
                    throw PrinterProtocol.ProtocolError.invalidReply
                case .flow(let pause):
                    paused = pause
                case .status(let flags):
                    statusCount += 1
                    guard expectingStatus, statusCount <= (rechecked ? 2 : 1) else {
                        throw PrinterProtocol.ProtocolError.invalidReply
                    }
                    // A delayed first reply can arrive alongside the recheck. A fault wins.
                    if bufferedStatus == nil || flags != 0 { bufferedStatus = flags }
                }
            }
            guard let status = bufferedStatus else { return nil }
            // A recheck can produce two separate notifications. Keep the first ready until the second or the deadline.
            if status == 0 && (replies.hasPartialReply || (rechecked && statusCount == 1)) { return nil }
            bufferedStatus = nil
            statusCount = 0
            return status
        }

        var resultAtDeadline: PrinterResult {
            if bufferedStatus == 0 && !replies.hasPartialReply { return .sent }
            return interrupted("Status unavailable.", missingStatus: true)
        }

        func interrupted(_ message: String, missingStatus: Bool) -> PrinterResult {
            guard index > 0 else { return .failed(message) }
            if missingStatus && index == frames.count {
                return .checkPaper("Sent, status unconfirmed. Check the paper before printing again.")
            }
            return .checkPaper("\(message) Check the paper before printing again.")
        }
    }

    private static let service = CBUUID(string: "AE30")
    private static let discoveryServices = [CBUUID(string: "AF30"), service]
    private static let write = CBUUID(string: "AE01")
    private static let notify = CBUUID(string: "AE02")
    private static let paperCheckKey = "printer.needsPaperCheck"

    private let preferences: UserDefaults
    private var stage: Stage = .idle
    @ObservationIgnored private var job: Job?
    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var nearby: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var peer: CBPeripheral?
    @ObservationIgnored private var output: CBCharacteristic?
    @ObservationIgnored private var input: CBCharacteristic?
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private var pacing: Task<Void, Never>?

    init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
        super.init()
        if let savedID = preferences.string(forKey: "printer.identifier"), let id = UUID(uuidString: savedID) {
            let name = preferences.string(forKey: "printer.name") ?? "Mini Printer"
            devices = [PrinterDevice(id: id, name: name)]
            selectedID = id
            status = idleMessage
        }
        if preferences.bool(forKey: Self.paperCheckKey) {
            lastResult = .checkPaper("A previous print may be incomplete. Check the paper before printing again.")
        }
    }

    func select(_ id: UUID?) {
        guard stage == .idle || stage == .scanning else { return }
        if let id {
            guard let device = devices.first(where: { $0.id == id }) else { return }
            preferences.set(id.uuidString, forKey: "printer.identifier")
            preferences.set(device.name, forKey: "printer.name")
        } else {
            preferences.removeObject(forKey: "printer.identifier")
            preferences.removeObject(forKey: "printer.name")
        }
        if selectedID != id { lastSuccessfulCheck = nil }
        selectedID = id
        if isScanning { stopScan() }
        status = idleMessage
    }

    func scan() {
        guard stage == .idle else { return }
        devices = devices.filter { $0.id == selectedID }.map { PrinterDevice(id: $0.id, name: $0.name) }
        nearby.removeAll()
        stage = .startingScan
        status = "Starting Bluetooth…"
        setTimeout(.seconds(25)) { controller in
            controller.stopScan()
            controller.status = "Bluetooth setup timed out. Check permissions, then scan again."
        }
        activateBluetooth()
    }

    func stopScan() {
        guard isScanning else { return }
        central?.stopScan()
        timeout?.cancel()
        stage = .idle
        if let selectedID {
            status = nearby[selectedID] == nil
                ? "Your saved printer didn’t appear in this scan. Try Check Connection or scan again."
                : "Found your saved printer. Use Check Connection to get its status."
        } else if nearby.isEmpty {
            status = "No printer found. Wake your CTP500TL and close CorePrint, then scan again."
        } else {
            status = "Select your CTP500TL."
        }
    }

    func acknowledgeResult() {
        guard isIdle else { return }
        if status == resultMessage, !bluetoothUnavailable { status = idleMessage }
        if case .checkPaper = lastResult { preferences.removeObject(forKey: Self.paperCheckKey) }
        lastResult = nil
    }

    func checkConnection() {
        guard canPrint, let selectedID else { return }
        start(Job(target: selectedID, frames: [], pace: .zero))
    }

    func print(_ review: PrintReview, options: PrintOptions) {
        guard canPrint, let selectedID else { return }
        if case .checkPaper = lastResult { return }
        do {
            let frames = try PrinterProtocol.jobFrames(rows: review.raster.rows, options: options)
            lastPrintReview = review
            lastResult = nil
            start(Job(target: selectedID, frames: frames, pace: options.pacing.interval))
        } catch {
            fail(error.localizedDescription)
        }
    }

    private func start(_ request: Job) {
        job = request
        stage = .startingPrint
        status = "Starting Bluetooth…"
        setTimeout(.seconds(25)) { $0.fail("Bluetooth setup timed out. Check permissions and try again.") }
        activateBluetooth()
    }

    func cancel() {
        if isScanning {
            stopScan()
        } else if isChecking {
            fail("Connection check canceled.")
        } else if isPrinting {
            fail("Sending stopped.", missingStatus: true)
        }
    }

    private func activateBluetooth() {
        if let central {
            centralManagerDidUpdateState(central)
        } else {
            // Delegate callbacks are delivered on the same main queue as the observable state.
            central = CBCentralManager(delegate: self, queue: nil)
        }
    }

    private func setTimeout(_ interval: Duration, action: @escaping @MainActor (PrinterController) -> Void) {
        timeout?.cancel()
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: interval) } catch { return }
            guard !Task.isCancelled, let self else { return }
            action(self)
        }
    }

    private func advance(_ next: Stage, status message: String, timeout interval: Duration, onTimeout: String) {
        stage = next
        status = message
        setTimeout(interval) { $0.fail(onTimeout) }
    }

    private func findTarget(_ target: UUID, with central: CBCentralManager) {
        if let peripheral = nearby[target] ?? central.retrievePeripherals(withIdentifiers: [target]).first {
            connect(peripheral, with: central)
        } else {
            locate(with: central)
        }
    }

    private func locate(with central: CBCentralManager) {
        advance(.locating, status: "Looking for your printer…", timeout: .seconds(8),
                onTimeout: "Printer unavailable. Turn it on and close CorePrint, then try again.")
        central.scanForPeripherals(withServices: Self.discoveryServices)
    }

    private func connect(_ peripheral: CBPeripheral, with central: CBCentralManager) {
        central.stopScan()
        peer = peripheral
        peripheral.delegate = self
        advance(.connecting, status: "Connecting to your printer…", timeout: .seconds(10),
                onTimeout: "Connection timed out. Wake your printer and close CorePrint.")
        if peripheral.state == .connected {
            centralManager(central, didConnect: peripheral)
        } else {
            central.connect(peripheral)
        }
    }

    private func fail(_ message: String, missingStatus: Bool = false) {
        if let target = job?.target { nearby[target] = nil }
        if isChecking {
            endSession(message)
        } else {
            finish(job?.interrupted(message, missingStatus: missingStatus) ?? .failed(message))
        }
    }

    private func finish(_ result: PrinterResult) {
        if result == .sent { preferences.removeObject(forKey: Self.paperCheckKey) }
        lastResult = result
        endSession(result.message)
    }

    private func endSession(_ message: String) {
        timeout?.cancel()
        pacing?.cancel()
        pacing = nil
        central?.stopScan()
        job = nil
        output = nil
        input = nil
        status = message

        if let peer, peer.state != .disconnected, let central, central.state == .poweredOn {
            stage = .disconnecting
            peer.delegate = nil
            central.cancelPeripheralConnection(peer)
            setTimeout(.seconds(5)) {
                $0.central?.delegate = nil
                $0.central = nil
                $0.nearby.removeAll()
                $0.disconnected()
            }
        } else {
            disconnected()
        }
    }

    private func disconnected() {
        timeout?.cancel()
        peer?.delegate = nil
        peer = nil
        stage = .idle
    }

    private func sendWhenReady(_ peripheral: CBPeripheral) {
        guard peer === peripheral, let output else { return }
        guard peripheral.state == .connected else {
            fail("The printer disconnected.", missingStatus: true)
            return
        }
        guard peripheral.canSendWriteWithoutResponse, let job, job.canWrite else { return }
        if stage == .preflightWrite {
            advance(.preflightReply, status: "Checking printer status…", timeout: .seconds(4),
                    onTimeout: "The printer did not answer the preflight status check.")
            peripheral.writeValue(PrinterProtocol.statusQuery, for: output, type: .withoutResponse)
            return
        }

        guard stage == .writing, pacing == nil else { return }
        let index = job.index
        guard job.frames.indices.contains(index) else { return }
        // Quit can bypass cancellation. Record only that a strip may be in flight.
        if index == 0 { preferences.set(true, forKey: Self.paperCheckKey) }
        self.job?.index += 1
        if index == job.frames.count - 1 {
            stage = .finalReply
            status = "Sent. Waiting for printer status…"
            setTimeout(.seconds(6)) { $0.awaitFinalStatus() }
        }
        peripheral.writeValue(job.frames[index], for: output, type: .withoutResponse)

        if stage == .writing {
            let id = job.id, pace = job.pace
            pacing = Task { [weak self] in
                do { try await Task.sleep(for: pace) } catch { return }
                guard !Task.isCancelled, let self, let peer, self.job?.id == id else { return }
                pacing = nil
                sendWhenReady(peer)
            }
        }
    }

    private func awaitFinalStatus() {
        guard stage == .finalReply, let count = job?.frames.count else { return }
        // Allow the printer to finish a long strip. Never replay setup, rows or feed.
        setTimeout(.seconds(count > 320 ? 10 : 6)) { controller in
            guard controller.stage == .finalReply, let job = controller.job else { return }
            let result = job.resultAtDeadline
            if result != .sent { controller.nearby[job.target] = nil }
            controller.finish(result)
        }
        guard let peer, let output, peer.state == .connected, peer.canSendWriteWithoutResponse,
              let query = job?.finalStatusProbe() else { return }
        peer.writeValue(query, for: output, type: .withoutResponse)
    }

    private func finishCheck(version: String? = nil) {
        lastSuccessfulCheck = (.now, version)
        endSession("Printer replied. No paper used.")
    }

    private func failStatus(_ flags: UInt8) {
        let code = String(format: "%02X", flags)
        fail("Printer reported status 0x\(code). Check paper, cover and charge.")
    }

    private func processReplies(_ value: Data, from peripheral: CBPeripheral) throws {
        if stage == .deviceInfo {
            guard let replies = try? job?.replies.append(value) else { finishCheck(); return }
            guard !replies.isEmpty else { return }
            for case .status(let flags) in replies where flags != 0 {
                failStatus(flags)
                return
            }
            guard replies.count == 1, case .deviceVersion(let version) = replies[0],
                  job?.replies.hasPartialReply == false else { finishCheck(); return }
            finishCheck(version: version)
            return
        }
        let expectingStatus = stage == .preflightReply || stage == .finalReply
        if let flags = try job?.receive(value, expectingStatus: expectingStatus) {
            guard flags == 0 else { failStatus(flags); return }
            if stage == .finalReply {
                finish(.sent)
                return
            }
            if isChecking {
                // Version is optional. Only ask after a paperless check, never during a print.
                guard let output, job?.canWrite == true, peripheral.state == .connected,
                      peripheral.canSendWriteWithoutResponse else {
                    finishCheck()
                    return
                }
                stage = .deviceInfo
                setTimeout(.seconds(2)) { $0.finishCheck() }
                peripheral.writeValue(PrinterProtocol.deviceInfoQuery, for: output, type: .withoutResponse)
                return
            }
            advance(.writing, status: "Sending the print…", timeout: .seconds(30),
                    onTimeout: "Sending timed out.")
        }
        if stage == .writing || stage == .preflightWrite { sendWhenReady(peripheral) }
    }
}

extension PrinterController: @preconcurrency CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard self.central === central else { return }
        if central.state == .poweredOn {
            if bluetoothUnavailable, stage == .idle {
                status = idleMessage
            }
            bluetoothUnavailable = false
            if stage == .startingScan {
                stage = .scanning
                status = "Scanning for CTP500TL printers…"
                setTimeout(.seconds(8)) { $0.stopScan() }
                central.scanForPeripherals(withServices: Self.discoveryServices)
            } else if stage == .startingPrint, let job {
                findTarget(job.target, with: central)
            }
            return
        }

        let message: String
        switch central.state {
        case .unknown, .resetting: return
        case .poweredOff: message = "Turn on Bluetooth in System Settings."
        case .unauthorized: message = "Allow HowlSpool in System Settings → Privacy & Security → Bluetooth."
        case .unsupported: message = "This Mac does not support Bluetooth Low Energy."
        case .poweredOn: return
        @unknown default: message = "Bluetooth is unavailable."
        }
        bluetoothUnavailable = true
        nearby.removeAll()
        if isActive {
            fail(message, missingStatus: true)
        } else {
            if isScanning { stopScan() }
            if stage == .disconnecting { disconnected() }
            status = message
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi: NSNumber) {
        guard self.central === central, stage == .scanning || stage == .locating else { return }
        let id = peripheral.identifier
        if stage == .locating {
            if id == job?.target { connect(peripheral, with: central) }
            return
        }
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? "Pocket printer"
        nearby[id] = peripheral
        let device = PrinterDevice(id: id, name: name, scanRSSI: rssi.intValue)
        if let index = devices.firstIndex(where: { $0.id == id }) {
            devices[index] = device
        } else {
            devices.append(device)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard self.central === central, peer === peripheral, stage == .connecting else { return }
        advance(.services, status: "Verifying the printer profile…", timeout: .seconds(5),
                onTimeout: "The printer profile could not be read.")
        peripheral.discoverServices([Self.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        connectionEnded(central, peripheral: peripheral, message: "Could not connect. Wake the printer and close CorePrint.")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        connectionEnded(central, peripheral: peripheral, message: "The printer disconnected.")
    }

    private func connectionEnded(_ central: CBCentralManager, peripheral: CBPeripheral, message: String) {
        guard self.central === central, peer === peripheral else { return }
        if stage == .disconnecting {
            disconnected()
        } else if stage == .deviceInfo {
            finishCheck()
        } else if isActive, central.state == .poweredOn, job?.retryDiscovery() == true {
            nearby[peripheral.identifier] = nil
            peripheral.delegate = nil
            peer = nil
            input = nil
            output = nil
            locate(with: central)
        } else if isActive {
            fail(message, missingStatus: true)
        }
    }
}

extension PrinterController: @preconcurrency CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard peer === peripheral, isActive, invalidatedServices.contains(where: { $0.uuid == Self.service }) else {
            return
        }
        fail("The printer's Bluetooth service changed during the attempt.")
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peer === peripheral, stage == .services else { return }
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
            fail("This printer does not expose the CTP500TL service.")
            return
        }
        advance(.characteristics, status: "Verifying the printer profile…", timeout: .seconds(5),
                onTimeout: "The printer endpoints could not be read.")
        peripheral.discoverCharacteristics([Self.write, Self.notify], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peer === peripheral, stage == .characteristics, service.uuid == Self.service else { return }
        guard error == nil,
              let input = service.characteristics?.first(where: { $0.uuid == Self.notify }),
              let output = service.characteristics?.first(where: { $0.uuid == Self.write }),
              input.properties.contains(.notify), output.properties.contains(.writeWithoutResponse) else {
            fail("This printer does not have the expected write and status endpoints.")
            return
        }
        guard peripheral.maximumWriteValueLength(for: .withoutResponse) >= PrinterProtocol.maxFrameLength else {
            fail("The Bluetooth connection cannot carry a full row.")
            return
        }
        self.input = input
        self.output = output
        advance(.subscribing, status: "Enabling printer status updates…", timeout: .seconds(5),
                onTimeout: "The printer did not enable status updates.")
        peripheral.setNotifyValue(true, for: input)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard peer === peripheral, input === characteristic, isActive else { return }
        guard error == nil, characteristic.isNotifying else {
            fail("Printer status updates are unavailable.")
            return
        }
        guard stage == .subscribing else { return }
        advance(.preflightWrite, status: "Checking printer status…", timeout: .seconds(4),
                onTimeout: "The connection did not accept the status query.")
        sendWhenReady(peripheral)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peer === peripheral, input === characteristic, isActive else { return }
        guard error == nil, let value = characteristic.value else {
            if stage == .deviceInfo { finishCheck(); return }
            fail("The printer status reply could not be read.")
            return
        }
        do {
            try processReplies(value, from: peripheral)
        } catch {
            fail(error.localizedDescription)
        }
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        sendWhenReady(peripheral)
    }
}
