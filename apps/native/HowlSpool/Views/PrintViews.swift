//
//  PrintViews.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

struct PreviewPane: View {
    let raster: LayoutRaster?
    let issue: String?
    var isUpdating = false
    var title = "Paper Preview"

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            stage
            Divider()
            footer
        }
    }

    private var status: (title: String, symbol: String, tone: SetupStatus.Tone) {
        if !isUpdating, issue != nil { return ("Error", "exclamationmark.circle", .neutral) }
        guard let raster else { return ("Loading", "clock", .info) }
        if isUpdating { return ("Updating", "arrow.triangle.2.circlepath", .info) }
        if !raster.warnings.isEmpty { return ("Warning", "exclamationmark.triangle", .neutral) }
        return ("Ready", "checkmark.circle", .success)
    }

    private var header: some View {
        let state = status
        return HStack(spacing: 8) {
            Text(title).font(.headline).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            ZStack(alignment: .trailing) {
                SetupStatus(title: "Updating", systemImage: "clock").hidden().accessibilityHidden(true)
                SetupStatus(title: state.title, systemImage: state.symbol, tone: state.tone)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(state.title)
            .accessibilityIdentifier("previewStatus")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("previewHeader")
    }

    // Constrain the paper to the viewport. The chrome stays put while the renderer catches up.
    private var stage: some View {
        Color(nsColor: .underPageBackgroundColor)
            .overlay {
                if !isUpdating, let issue {
                    ContentUnavailableView {
                        Label("Preview Unavailable", systemImage: "exclamationmark.circle")
                    } description: {
                        Text(issue)
                    }
                    .accessibilityIdentifier("previewIssue")
                } else if let raster {
                    paper(raster)
                } else {
                    ProgressView().accessibilityLabel("Rendering preview")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("previewStage")
    }

    private func paper(_ raster: LayoutRaster) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PaperStrip(raster: raster)
                ForEach(raster.warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: CGFloat(raster.width))
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, 22)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var footer: some View {
        let displayed = !isUpdating && issue != nil ? nil : raster
        return HStack(spacing: 8) {
            Label(displayed.map { "\($0.width) × \($0.height) dots" } ?? "— × — dots", systemImage: "ruler")
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("previewDimensions")
            Group {
                if let displayed {
                    Text("≈ \(PrinterProtocol.millimeters(forDots: displayed.height), format: .number.precision(.fractionLength(1))) mm")
                } else {
                    Text("— mm")
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .help("Height before the extra paper feed")
            .accessibilityIdentifier("previewLength")
        }
        .font(.callout.monospacedDigit())
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("previewFooter")
    }
}

private struct PaperCanvas: View {
    @Environment(\.accessibilityDifferentiateWithoutColor) private var simplify
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Color(nsColor: .underPageBackgroundColor)
            .overlay {
                if !simplify && contrast == .standard {
                    Canvas { context, size in
                        var dots = Path()
                        for y in stride(from: 8.0, to: size.height, by: 16) {
                            for x in stride(from: 8.0, to: size.width, by: 16) {
                                dots.addEllipse(in: CGRect(x: x, y: y, width: 1.4, height: 1.4))
                            }
                        }
                        context.fill(dots, with: .color(.primary.opacity(0.085)))
                    }
                }
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

private struct PaperStrip: View {
    let raster: LayoutRaster
    var feedRows = 0

    var body: some View {
        VStack(spacing: 0) {
            Image(raster.image, scale: 1, label: Text(raster.transcript.isEmpty ? "Monochrome paper preview" : raster.transcript))
                .interpolation(.none)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .accessibilityIdentifier("paperRaster")
            if feedRows > 0 {
                Color.white.aspectRatio(CGFloat(raster.width) / CGFloat(feedRows), contentMode: .fit)
                    .accessibilityHidden(true)
            }
        }
        .background(.white)
        .overlay(alignment: .bottom) {
            // The tear edge sits outside the raster. It never covers any printed pixels.
            Canvas { context, size in
                var edge = Path()
                for x in stride(from: 0.0, to: size.width, by: 8) {
                    edge.move(to: CGPoint(x: x, y: 0))
                    edge.addLine(to: CGPoint(x: x + 4, y: 4))
                    edge.addLine(to: CGPoint(x: x + 8, y: 0))
                }
                context.fill(edge, with: .color(.white))
            }
            .frame(height: 4).offset(y: 4).accessibilityHidden(true)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.14), radius: 10, y: 5)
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
    @State private var choosingPrinter = false
    @AppStorage("printer.pacing") private var pacing: PrintOptions.Pacing = .normal
    @AppStorage("printer.feed") private var feed: PrintOptions.Feed = .standard
    let job: PrintReview
    let printer: PrinterController
    var canSend = true
    let send: (PrintOptions) -> Void

    private var options: PrintOptions { PrintOptions(pacing: pacing, feed: feed) }
    private var needsPaperCheck: Bool {
        if case .checkPaper = printer.lastResult { return true }
        return false
    }

    var body: some View {
        if choosingPrinter {
            PrinterSetupView(printer: printer, done: { choosingPrinter = false }, testPrint: nil)
        } else {
            review
        }
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 24) {
                ScrollView {
                    PaperStrip(raster: job.raster, feedRows: feed.rawValue)
                        .frame(width: 218)
                        .padding(18)
                }
                .frame(width: 254, height: 304)
                .background { PaperCanvas() }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 12) {
                    Text(job.title).font(.title2.bold()).lineLimit(2)
                    if let name = printer.selectedDevice?.name {
                        Button { choosingPrinter = true } label: {
                            HStack {
                                Label(name, systemImage: "printer").lineLimit(1)
                                Image(systemName: "chevron.down").font(.caption2.bold())
                            }
                        }
                        .buttonStyle(.link)
                        .help("Change printer")
                        .disabled(!printer.isIdle)
                    } else {
                        Label("No printer selected", systemImage: "printer").foregroundStyle(.secondary)
                    }
                    Divider()
                    Text("Extra paper for tearing").font(.headline)
                    Picker("Extra paper for tearing", selection: $feed) {
                        Text("8 mm").tag(PrintOptions.Feed.short)
                        Text("10 mm").tag(PrintOptions.Feed.medium)
                        Text("12 mm").tag(PrintOptions.Feed.standard)
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    Text(feed == .standard ? "12 mm is the tested allowance." : "Check the bottom edge before tearing.")
                        .font(.caption).foregroundStyle(.secondary)
                    DisclosureGroup("Bluetooth send speed") {
                        Picker("Bluetooth send speed", selection: $pacing) {
                            Text("Normal").tag(PrintOptions.Pacing.normal)
                            Text("Slower").tag(PrintOptions.Pacing.slower)
                            Text("Slowest").tag(PrintOptions.Pacing.slowest)
                        }
                        .pickerStyle(.segmented).labelsHidden()
                        Text("Slow the transfer if rows go missing. Motor speed and heat stay the same.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(width: 270, alignment: .leading)
            }
            ForEach(job.raster.warnings, id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.triangle").font(.callout)
            }
            if needsPaperCheck {
                Toggle("I checked the previous print on paper.", isOn: $checkedPaper)
            }
            if !canSend {
                Label("This ticket is no longer available.", systemImage: "clock.badge.exclamationmark")
            } else if printer.bluetoothUnavailable {
                Label(printer.status, systemImage: "exclamationmark.triangle")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                let length = options.lengthInMillimeters(contentRows: job.raster.height)
                let summary = Text("1 copy · About \(length, format: .number.precision(.fractionLength(0))) mm total")
                summary
                    .foregroundStyle(.secondary).monospacedDigit()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Print summary")
                    .accessibilityValue(summary)
                    .accessibilityIdentifier("printSummary")
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                if printer.selectedID == nil {
                    Button("Choose Printer…") { choosingPrinter = true }
                        .buttonStyle(.borderedProminent)
                        .disabled(!canSend || !printer.isIdle)
                } else {
                    Button("Print One Copy") {
                        guard canSend, printer.canPrint, !needsPaperCheck || checkedPaper else { return }
                        if needsPaperCheck { printer.acknowledgeResult() }
                        send(options)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSend || !printer.canPrint || (needsPaperCheck && !checkedPaper))
                }
            }
        }
        .padding(22)
        .frame(width: 592)
    }
}

struct PrinterSetupView: View {
    let printer: PrinterController
    let done: () -> Void
    let testPrint: (() -> Void)?

    private static let sample = try? LayoutRenderer.testPrint()

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                SetupHeader(title: "Printer Setup", subtitle: "Core Innovations CTP500TL · Bluetooth",
                            systemImage: "printer")
                SetupCard {
                    scanControls
                    deviceList
                    connectionControls
                    Divider()
                    connectionStatus
                    if let device = printer.selectedDevice {
                        Divider()
                        printerDetails(device)
                    }
                }
                Text("The light blinks green for pairing and red for low battery. Close CorePrint first. HowlSpool disconnects after each job.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(22)
            Divider()
            footer
        }
        .frame(width: 592)
        .onDisappear {
            printer.stopScan()
            if printer.isChecking { printer.cancel() }
        }
    }

    private var scanControls: some View {
        HStack {
            Text("Printers").font(.headline).accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                if printer.isScanning { printer.stopScan() } else { printer.scan() }
            } label: {
                SetupActionLabel(title: printer.isScanning ? "Stop Scan" : "Scan for Printers",
                                 alternatives: ["Scan for Printers", "Stop Scan"],
                                 systemImage: printer.isScanning ? "stop.fill" : "dot.radiowaves.left.and.right")
            }
            .disabled(!printer.isIdle && !printer.isScanning)
            .accessibilityIdentifier("printerScanButton")
        }
    }

    private var deviceList: some View {
        List(printer.devices) { device in
            let selected = device.id == printer.selectedID
            Button { printer.select(device.id) } label: {
                HStack {
                    Label(device.name, systemImage: "printer")
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    if selected {
                        SetupStatus(title: "Selected", systemImage: "checkmark", tone: .info)
                    }
                }
                .frame(height: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(device.name)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .disabled(!printer.isIdle && !printer.isScanning)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(height: 112)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 9))
        .overlay {
            if printer.devices.isEmpty {
                VStack(spacing: 6) {
                    Text(printer.isScanning ? "Looking for printers…" : "No printers listed")
                        .font(.headline)
                    Text("Turn on your CTP500TL and keep it near your Mac.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityIdentifier("printerDeviceList")
    }

    private var connectionControls: some View {
        HStack(spacing: 10) {
            Button("Forget Selection") { printer.select(nil) }
                .disabled(printer.selectedID == nil || !printer.isIdle)
                .accessibilityIdentifier("printerForgetButton")
            Spacer()
            Text("Uses no paper.").font(.caption).foregroundStyle(.secondary)
            Button {
                if printer.isChecking { printer.cancel() } else { printer.checkConnection() }
            } label: {
                SetupActionLabel(title: printer.isChecking ? "Cancel Check" : "Check Connection",
                                 alternatives: ["Check Connection", "Cancel Check"],
                                 systemImage: printer.isChecking ? "xmark" : "waveform.path.ecg")
            }
            .disabled(!printer.isChecking && !printer.canPrint)
            .accessibilityIdentifier("printerCheckButton")
        }
    }

    private var connectionStatus: some View {
        HStack(alignment: .top, spacing: 8) {
            Group {
                if printer.isChecking || printer.isScanning {
                    ProgressView().controlSize(.small)
                } else if printer.bluetoothUnavailable {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                } else {
                    Image(systemName: "info.circle").foregroundStyle(.secondary)
                }
            }
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)
            Text(printer.status)
                .font(.callout)
                .lineLimit(2, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(printer.status)
                .accessibilityIdentifier("connectionStatus")
        }
    }

    private func printerDetails(_ device: PrinterDevice) -> some View {
        DisclosureGroup("Printer Details") {
            if let check = printer.lastSuccessfulCheck {
                printerDetail("Last successful check", value: check.date.formatted(date: .abbreviated, time: .shortened))
                if let version = check.version {
                    printerDetail("Device version", value: version)
                }
            }
            if let signal = device.scanSignalDBm {
                printerDetail("Last scan signal", value: "\(signal) dBm")
            }
            printerDetail("Print width", value: "\(PrinterProtocol.width) dots")
        }
        .font(.callout.monospacedDigit())
    }

    private func printerDetail(_ title: String, value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if testPrint != nil, let sample = Self.sample {
                PaperStrip(raster: sample)
                    .frame(width: 144)
                    .accessibilityLabel("Test strip preview, Hello World")
            }
            Spacer()
            Button(testPrint == nil ? "Back to Review" : "Done", action: done)
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("printerDoneButton")
            if let testPrint {
                Button("Review Test Print…", action: testPrint)
                    .buttonStyle(.borderedProminent)
                    .disabled(!printer.isIdle)
                    .accessibilityIdentifier("printerTestButton")
            }
        }
        .frame(height: 32)
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(.bar)
    }
}
