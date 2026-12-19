import SwiftUI

struct PreviewPane: View {
    let raster: LayoutRaster?
    let issue: String?
    var isUpdating = false
    var title = "Paper Preview"
    @State private var zoomed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    if isUpdating {
                        Text("Updating…").font(.caption).foregroundStyle(.secondary)
                    } else if let raster {
                        Text("\(raster.width) × \(raster.height) dots")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Picker("Preview scale", selection: $zoomed) {
                    Text("Fit").tag(false)
                    Text("2×").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 93)
                .disabled(raster == nil)
            }
            .padding(14)
            Divider()

            if let raster {
                GeometryReader { geometry in
                    ScrollView(zoomed ? [.horizontal, .vertical] : .vertical) {
                        VStack(spacing: 12) {
                            PaperStrip(raster: raster)
                                .frame(width: zoomed ? 768 : min(384, max(1, geometry.size.width - 32)))
                            ForEach(raster.warnings, id: \.self) {
                                Label($0, systemImage: "exclamationmark.triangle")
                                    .font(.callout)
                                    .frame(maxWidth: 384)
                            }
                        }
                        .frame(minWidth: max(1, geometry.size.width - 32))
                        .padding(16)
                    }
                }
                .background(Color(nsColor: .underPageBackgroundColor))
            } else if let issue {
                ContentUnavailableView {
                    Label("Preview Unavailable", systemImage: "exclamationmark.circle")
                } description: {
                    Text(issue)
                }
                .accessibilityIdentifier("previewIssue")
            } else {
                ProgressView("Rendering preview…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

struct PrintReview: Identifiable {
    var id = UUID()
    let title: String
    let raster: LayoutRaster
}

struct PrintReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var checkedPaper = false
    let job: PrintReview
    let printer: PrinterController
    var canSend = true
    let send: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(job.title).font(.title2.bold())
                Text("One copy · About \(length, format: .number.precision(.fractionLength(0))) mm including feed")
                    .foregroundStyle(.secondary)
            }
            ScrollView {
                PaperStrip(raster: job.raster)
                    .padding(16)
                    .frame(maxWidth: .infinity)
                ForEach(job.raster.warnings, id: \.self) {
                    Text($0).font(.callout).padding(.horizontal, 16)
                }
            }
            .frame(maxHeight: 350)
            .background(Color(nsColor: .underPageBackgroundColor), in: RoundedRectangle(cornerRadius: 10))

            if needsPaperCheck {
                Toggle("I checked the paper after the interrupted print.", isOn: $checkedPaper)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Print One Copy", action: send)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSend || !printer.canPrint || (needsPaperCheck && !checkedPaper))
            }
        }
        .padding(22)
        .frame(width: 450)
    }

    private var length: Double {
        Double(job.raster.height + PrinterProtocol.tearRows) * 25.4 / 200
    }

    private var needsPaperCheck: Bool {
        if case .checkPaper = printer.lastResult { return true }
        return false
    }
}

private struct PaperStrip: View {
    let raster: LayoutRaster

    var body: some View {
        VStack(spacing: 0) {
            UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)
                .fill(Color(red: 9.0 / 255, green: 21.0 / 255, blue: 51.0 / 255))
                .frame(height: 13)
                .overlay(alignment: .top) {
                    Capsule().fill(Color(red: 15.0 / 255, green: 172.0 / 255, blue: 237.0 / 255))
                        .frame(width: 27, height: 3)
                        .padding(.top, 5)
                }
                .accessibilityHidden(true)
            Image(raster.image, scale: 1, label: Text(raster.transcript.isEmpty ? "Monochrome paper preview" : raster.transcript))
                .interpolation(.none)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .background(.white)
                .accessibilityIdentifier("paperRaster")
        }
        .shadow(color: .black.opacity(0.12), radius: 9, y: 5)
    }
}

struct PrinterSetupView: View {
    @Environment(\.dismiss) private var dismiss
    let printer: PrinterController
    let testPrint: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Printer Setup").font(.title2.bold())
            Text("Turn on your CTP500TL, load the roll and close CorePrint on other devices. Scan and choose your printer.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if printer.isScanning {
                    ProgressView().controlSize(.small)
                    Button("Stop Scan") { printer.stopScan() }
                } else {
                    Button("Scan for Printers", systemImage: "dot.radiowaves.left.and.right") { printer.scan() }
                }
                Spacer()
                if printer.selectedID != nil {
                    Button("Forget Selection") { printer.select(nil) }
                }
            }
            if !printer.devices.isEmpty {
                List(printer.devices) { device in
                    Button {
                        printer.select(device.id)
                    } label: {
                        HStack {
                            Label(device.name, systemImage: "printer")
                            Spacer()
                            if device.id == printer.selectedID {
                                Label("Selected", systemImage: "checkmark").font(.callout)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .frame(minHeight: 100, maxHeight: 170)
            }
            Text(printer.status).font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            if printer.bluetoothUnavailable {
                Text("Review Bluetooth access in System Settings → Privacy & Security → Bluetooth.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Review Test Print…", action: testPrint)
                    .buttonStyle(.borderedProminent)
                    .disabled(!printer.canPrint)
            }
        }
        .padding(24)
        .frame(width: 470)
    }
}
