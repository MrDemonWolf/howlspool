//
//  PrintViews.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

extension PrinterController {
    var selectionName: String? { devices.first { $0.id == selectedID }?.name }
}

struct PreviewPane: View {
    let raster: LayoutRaster?
    let issue: String?
    var isUpdating = false
    var title = "Paper Preview"
    @State private var zoomed = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(title).font(.headline).lineLimit(1)
                if isUpdating {
                    ProgressView().controlSize(.small).accessibilityLabel("Updating preview")
                }
                Spacer(minLength: 0)
                Picker("Preview scale", selection: $zoomed) {
                    Text("Fit").tag(false)
                    Text("2×").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 92)
                .disabled(raster == nil)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            if let raster {
                GeometryReader { geometry in
                    let available = max(1, geometry.size.width - 44)
                    ScrollView(zoomed ? [.horizontal, .vertical] : .vertical) {
                        VStack(spacing: 16) {
                            PaperStrip(raster: raster)
                                .frame(width: zoomed ? 768 : min(384, available))
                            ForEach(raster.warnings, id: \.self) { warning in
                                Label(warning, systemImage: "exclamationmark.triangle")
                                    .font(.callout).frame(maxWidth: min(384, available))
                            }
                        }
                        .frame(minWidth: available)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 20)
                    }
                }
                Divider()
                HStack {
                    Label("\(raster.width) × \(raster.height) dots", systemImage: "ruler")
                    Spacer()
                    Text("≈ \(PrinterProtocol.millimeters(forDots: raster.height), format: .number.precision(.fractionLength(1))) mm")
                        .help("Height before the extra paper feed")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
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
        .background { PaperCanvas() }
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
                    if let name = printer.selectionName {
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
                    Text("Bluetooth send speed").font(.headline)
                    Picker("Bluetooth send speed", selection: $pacing) {
                        Text("Normal").tag(PrintOptions.Pacing.normal)
                        Text("Slower").tag(PrintOptions.Pacing.slower)
                        Text("Slowest").tag(PrintOptions.Pacing.slowest)
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    Text("Try a slower transfer if rows go missing. Motor speed and heat stay the same.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Text("Extra paper for tearing").font(.headline)
                    Picker("Extra paper for tearing", selection: $feed) {
                        Text("8 mm").tag(PrintOptions.Feed.short)
                        Text("10 mm").tag(PrintOptions.Feed.medium)
                        Text("12 mm").tag(PrintOptions.Feed.standard)
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    Text(feed == .standard ? "12 mm is the tested allowance." : "Check the bottom edge before tearing.")
                        .font(.caption).foregroundStyle(.secondary)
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
                Text("1 copy · About \(options.lengthInMillimeters(contentRows: job.raster.height), format: .number.precision(.fractionLength(0))) mm total")
                    .foregroundStyle(.secondary).monospacedDigit()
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

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "printer").font(.largeTitle).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Printer Setup").font(.title2.bold())
                    Text("Core Innovations CTP500TL · Bluetooth")
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            Text("Blinking green means pairing mode. HowlSpool connects for each job, then disconnects. Close CorePrint on other devices.")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if printer.isScanning {
                    Button("Stop Scan", action: printer.stopScan)
                    ProgressView().controlSize(.small)
                } else {
                    Button("Scan for Printers", systemImage: "dot.radiowaves.left.and.right", action: printer.scan)
                        .disabled(!printer.isIdle)
                }
                Spacer()
                if printer.selectedID != nil {
                    Button("Forget Selection") { printer.select(nil) }
                        .disabled(!printer.isIdle)
                }
            }
            if !printer.devices.isEmpty {
                List(printer.devices) { device in
                    Button { printer.select(device.id) } label: {
                        HStack {
                            Label(device.name, systemImage: "printer")
                            Spacer()
                            if device.id == printer.selectedID {
                                Label("Selected", systemImage: "checkmark").font(.callout).foregroundStyle(.tint)
                            }
                        }
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!printer.isIdle && !printer.isScanning)
                }
                .frame(height: min(116, 10 + CGFloat(printer.devices.count) * 38))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            HStack(alignment: .top, spacing: 9) {
                if printer.isChecking {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: printer.bluetoothUnavailable ? "exclamationmark.triangle" : "info.circle")
                        .foregroundStyle(.secondary)
                }
                Text(printer.status)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("connectionStatus")
            }
            .font(.callout)
            if printer.selectedID != nil {
                HStack {
                    if printer.isChecking {
                        Button("Cancel Check", action: printer.cancel)
                    } else {
                        Button("Check Connection", action: printer.checkConnection)
                            .disabled(!printer.canPrint)
                    }
                    Text("Uses no paper.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Divider()
            HStack {
                Spacer()
                Button(testPrint == nil ? "Back to Review" : "Done", action: done)
                    .keyboardShortcut(.cancelAction)
                if let testPrint {
                    Button("Review Test Print…", action: testPrint)
                        .buttonStyle(.borderedProminent)
                        .disabled(!printer.isIdle)
                }
            }
        }
        .padding(22)
        .frame(width: 475)
        .onDisappear {
            printer.stopScan()
            if printer.isChecking { printer.cancel() }
        }
    }
}
