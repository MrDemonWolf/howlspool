import CoreBluetooth
import Foundation
import Observation

struct PrinterDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
}

enum PrinterResult: Equatable {
    case sent
    case failed(String)
    case checkPaper(String)
}

@MainActor
@Observable
final class PrinterController: NSObject {
    private(set) var devices: [PrinterDevice] = []
    private(set) var selectedID: UUID?
    private(set) var status = "Scan for your printer to get started."
    private(set) var lastResult: PrinterResult?
    private(set) var bluetoothUnavailable = false

    var isScanning: Bool { stage == .startingScan || stage == .scanning }
    var isPrinting: Bool { stage != .idle && stage != .disconnecting && !isScanning }
    var canPrint: Bool { selectedID != nil && stage == .idle && !bluetoothUnavailable }

    private enum Stage {
        case idle, startingScan, scanning, startingPrint, locating, connecting, services
        case characteristics, subscribing, preflightWrite, preflightReply, writing, finalReply, disconnecting
    }

    private struct Job {
        let id = UUID()
        let target: UUID
        let frames: [Data]
        var index = 0
        var paused = false
        var replies = PrinterProtocol.ReplyBuffer()
    }

    private static let advertisedService = CBUUID(string: "AF30")
    private static let service = CBUUID(string: "AE30")
    private static let write = CBUUID(string: "AE01")
    private static let notify = CBUUID(string: "AE02")

    private var stage: Stage = .idle
    @ObservationIgnored private var job: Job?
    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var nearby: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var peer: CBPeripheral?
    @ObservationIgnored private var output: CBCharacteristic?
    @ObservationIgnored private var input: CBCharacteristic?
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private var pacing: Task<Void, Never>?

    override init() {
        super.init()
        let preferences = UserDefaults.standard
        if let savedID = preferences.string(forKey: "printer.identifier"), let id = UUID(uuidString: savedID) {
            let name = preferences.string(forKey: "printer.name") ?? "Mini Printer"
            devices = [PrinterDevice(id: id, name: name)]
            selectedID = id
            status = "Printer saved. Ready to connect when you print."
        }
    }

    func select(_ id: UUID?) {
        guard stage == .idle || stage == .scanning else { return }
        let preferences = UserDefaults.standard
        if let id {
            guard let device = devices.first(where: { $0.id == id }) else { return }
            preferences.set(id.uuidString, forKey: "printer.identifier")
            preferences.set(device.name, forKey: "printer.name")
        } else {
            preferences.removeObject(forKey: "printer.identifier")
            preferences.removeObject(forKey: "printer.name")
        }
        selectedID = id
        if isScanning { stopScan() }
        status = id == nil ? "Scan for your printer to get started." : "Printer selected. Ready to connect when you print."
    }

    func scan() {
        guard stage == .idle else { return }
        devices.removeAll { $0.id != selectedID }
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
        if nearby.isEmpty {
            status = "No printer found. Wake your CTP500TL and close CorePrint, then scan again."
        } else {
            status = "Select your CTP500TL."
        }
    }

    func printRows(_ rows: [Data]) {
        guard canPrint, let selectedID else { return }
        do {
            job = Job(target: selectedID, frames: try PrinterProtocol.jobFrames(rows: rows))
        } catch {
            fail(error.localizedDescription)
            return
        }
        lastResult = nil
        stage = .startingPrint
        status = "Starting Bluetooth…"
        setTimeout(.seconds(25)) { $0.fail("Bluetooth setup timed out. Check permissions and try again.") }
        activateBluetooth()
    }

    func cancel() {
        if isScanning {
            stopScan()
        } else if isPrinting {
            fail("Print canceled.")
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
        if let peripheral = nearby[target] {
            connect(peripheral, with: central)
        } else {
            advance(.locating, status: "Looking for your printer…", timeout: .seconds(8),
                    onTimeout: "Printer unavailable. Wake it and close CorePrint, then try again.")
            central.scanForPeripherals(withServices: nil)
        }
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

    private func fail(_ message: String) {
        if let target = job?.target { nearby[target] = nil }
        if let job, job.index > 0 {
            finish(.checkPaper(message), message: "Check paper. \(message) The job will need a manual retry.")
        } else {
            finish(.failed(message), message: message)
        }
    }

    private func finish(_ result: PrinterResult, message: String) {
        timeout?.cancel()
        pacing?.cancel()
        pacing = nil
        central?.stopScan()
        job = nil
        output = nil
        input = nil
        lastResult = result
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
            fail("The printer disconnected.")
            return
        }
        guard peripheral.canSendWriteWithoutResponse else { return }
        if stage == .preflightWrite {
            advance(.preflightReply, status: "Checking printer status…", timeout: .seconds(4),
                    onTimeout: "The printer did not answer the preflight status check.")
            peripheral.writeValue(PrinterProtocol.statusQuery, for: output, type: .withoutResponse)
            return
        }

        guard stage == .writing, pacing == nil, let job, !job.paused else { return }
        let index = job.index
        guard job.frames.indices.contains(index) else { return }
        self.job?.index += 1
        if index == job.frames.count - 1 {
            advance(.finalReply, status: "Waiting for final status…", timeout: .seconds(5),
                    onTimeout: "No final status arrived.")
        }
        peripheral.writeValue(job.frames[index], for: output, type: .withoutResponse)

        if stage == .writing {
            let id = job.id
            pacing = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(14)) } catch { return }
                guard !Task.isCancelled, let self, let peer, self.job?.id == id else { return }
                pacing = nil
                sendWhenReady(peer)
            }
        }
    }

    private func processReplies(_ value: Data, from peripheral: CBPeripheral) throws {
        guard let replies = try job?.replies.append(value) else { return }
        var flags: UInt8?
        for reply in replies {
            switch reply {
            case .flow(let paused):
                job?.paused = paused
            case .status(let currentFlags):
                guard flags == nil, stage == .preflightReply || stage == .finalReply else {
                    throw PrinterProtocol.ProtocolError.invalidReply
                }
                flags = currentFlags
            }
        }

        if let flags {
            guard flags == 0 else {
                let code = String(format: "%02X", flags)
                fail("Printer reported status 0x\(code). Check paper, cover and charge.")
                return
            }
            if stage == .finalReply {
                finish(.sent, message: "Sent. Check the paper to confirm the result.")
                return
            }
            advance(.writing, status: "Sending the print…", timeout: .seconds(30),
                    onTimeout: "Sending timed out.")
        }
        if stage == .writing { sendWhenReady(peripheral) }
    }
}

extension PrinterController: @preconcurrency CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard self.central === central else { return }
        if central.state == .poweredOn {
            if bluetoothUnavailable, stage == .idle {
                status = selectedID == nil ? "Scan for your printer to get started."
                    : "Printer saved. Ready to connect when you print."
            }
            bluetoothUnavailable = false
            if stage == .startingScan {
                stage = .scanning
                status = "Scanning for CTP500TL printers…"
                setTimeout(.seconds(8)) { $0.stopScan() }
                central.scanForPeripherals(withServices: nil)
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
        if isPrinting {
            fail(message)
        } else {
            if isScanning { stopScan() }
            if stage == .disconnecting { disconnected() }
            status = message
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi: NSNumber) {
        guard self.central === central, stage == .scanning || stage == .locating else { return }
        let advertised = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? [])
            + (advertisementData[CBAdvertisementDataOverflowServiceUUIDsKey] as? [CBUUID] ?? [])
        guard advertised.contains(Self.advertisedService) || advertised.contains(Self.service) else { return }
        let id = peripheral.identifier
        if stage == .locating {
            if id == job?.target { connect(peripheral, with: central) }
            return
        }
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? "Pocket printer"
        nearby[id] = peripheral
        let device = PrinterDevice(id: id, name: name)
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
        } else if isPrinting {
            fail(message)
        }
    }
}

extension PrinterController: @preconcurrency CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard peer === peripheral, isPrinting, invalidatedServices.contains(where: { $0.uuid == Self.service }) else {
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
        guard peer === peripheral, input === characteristic, isPrinting else { return }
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
        guard peer === peripheral, input === characteristic, isPrinting else { return }
        guard error == nil, let value = characteristic.value else {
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
