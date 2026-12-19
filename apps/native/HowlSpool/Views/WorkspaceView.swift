//
//  WorkspaceView.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

struct WorkspaceView: View {
    let printer: PrinterController
    let library: TemplateLibrary
    let assets: AssetLibrary
    let twitch: TwitchConnection
    let rules: TwitchRules

    private enum Selection: Hashable {
        case assets
        case twitch
        case starter(LayoutTemplate.Kind)
        case saved(UUID)
    }

    @State private var selection: Selection? = .starter(.note)
    @State private var drafts = Dictionary(uniqueKeysWithValues: LayoutTemplate.Kind.starters.map {
        (Selection.starter($0), LayoutTemplate.starter($0))
    })
    @State private var showPrinters = false
    @State private var testRequested = false
    @State private var review: PrintReview?
    @State private var testIssue: String?

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(spacing: 0) {
                detail.frame(maxWidth: .infinity, maxHeight: .infinity)
                if printer.isPrinting || printer.lastResult != nil {
                    Divider()
                    printStatus
                }
            }
        }
        .sheet(isPresented: $showPrinters, onDismiss: finishPrinterSetup) {
            PrinterSetupView(printer: printer, done: { showPrinters = false }, testPrint: {
                testRequested = true
                showPrinters = false
            })
        }
        .sheet(item: $review) { job in
            PrintReviewView(job: job, printer: printer) { options in
                review = nil
                printer.printRows(job.raster.rows, options: options)
            }
        }
        .alert("Couldn’t Create Test Print", isPresented: Binding(
            get: { testIssue != nil }, set: { if !$0 { testIssue = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(testIssue ?? "")
        }
        .onChange(of: twitch.isListening) { _, listening in
            if listening, let broadcaster = twitch.broadcasterID {
                rules.arm(broadcasterID: broadcaster)
            } else {
                rules.stop()
            }
        }
        .onDisappear(perform: stopActivity)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)) { _ in
            stopActivity()
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                Section("Templates") {
                    ForEach(LayoutTemplate.Kind.starters) { kind in
                        Label(kind.title, systemImage: icon(for: kind))
                            .tag(Selection.starter(kind))
                    }
                }
                Section("Tools") {
                    Label("Assets", systemImage: "photo.on.rectangle")
                        .tag(Selection.assets)
                    Label("Twitch Prints", systemImage: "bolt.horizontal.circle")
                        .badge(rules.pending.count)
                        .tag(Selection.twitch)
                }
                if !library.templates.isEmpty {
                    Section("Saved templates") {
                        ForEach(library.templates) { template in
                            Label(template.name, systemImage: icon(for: template.kind))
                                .lineLimit(1)
                                .help(template.name)
                                .tag(Selection.saved(template.id))
                        }
                    }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 32)
            .padding(.top, 4)
            if twitch.isBusy || twitch.isListening {
                Button("Stop Twitch", systemImage: "stop.circle", action: stopTwitch)
                    .padding(.bottom, 12)
            }
            Divider()
            Button { showPrinters = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "printer.fill")
                        .font(.title3)
                        .foregroundStyle(Color(red: 15/255, green: 172/255, blue: 237/255))
                        .frame(width: 34, height: 34)
                        .background(Color(red: 9/255, green: 21/255, blue: 51/255), in: RoundedRectangle(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(printer.selectionName ?? "Printer Setup").font(.headline).lineLimit(1)
                        Text(printer.bluetoothUnavailable ? "Check Bluetooth" :
                             printer.selectedID == nil ? "Choose a printer" : "Connects on print")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Printer Setup")
            .accessibilityValue(printer.selectionName ?? "No printer selected")
            .help("Printer Setup · Check connection or print a test")
            .disabled(printer.isPrinting)
        }
        .frame(width: 208)
        .background(.bar)
    }

    private var printStatus: some View {
        HStack(spacing: 12) {
            if printer.isPrinting {
                ProgressView().controlSize(.small)
            } else if printer.lastResult == .sent {
                Image(systemName: "paperplane.fill").foregroundStyle(.tint)
            } else {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            Text(printer.isPrinting ? printer.status : printer.resultMessage ?? printer.status)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("printerStatus")
            if printer.isPrinting {
                Button(printer.awaitingStatus ? "Stop Waiting" : "Stop Sending", role: .destructive, action: stopActivity)
            } else if case .checkPaper = printer.lastResult {
                Button("I Checked the Paper") { printer.acknowledgeResult() }
                    .disabled(!printer.isIdle)
            } else {
                Button("Dismiss", systemImage: "xmark", action: printer.acknowledgeResult)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .disabled(!printer.isIdle)
                    .help("Dismiss print status")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.bar)
    }

    @ViewBuilder private var detail: some View {
        if selection == .assets {
            AssetLibraryView(library: assets, onPick: nil)
        } else if selection == .twitch {
            TwitchWorkspace(rules: rules, connection: twitch, library: library, printer: printer)
        } else if let selection, let initial = template(for: selection) {
            TemplateEditor(
                draft: Binding(
                    get: { drafts[selection] ?? initial },
                    set: { drafts[selection] = $0 }
                ),
                isSaved: library.templates.contains { $0.id == initial.id },
                saveIssue: library.loadIssue,
                canReview: printer.isIdle,
                assets: assets,
                save: { try save($0, asCopy: $1) },
                remove: { try remove(initial.id) },
                review: { review = PrintReview(title: initial.name, raster: $0) }
            )
            .id(selection)
        } else {
            ContentUnavailableView("Select a Template", systemImage: "doc")
        }
    }

    private func stopActivity() {
        printer.cancel()
        stopTwitch()
    }

    private func stopTwitch() {
        twitch.stop()
        rules.stop()
    }

    private func finishPrinterSetup() {
        guard testRequested else { return }
        testRequested = false
        do {
            review = PrintReview(title: "Test Print", raster: try LayoutRenderer.testPrint())
        } catch {
            testIssue = error.localizedDescription
        }
    }

    private func template(for selection: Selection) -> LayoutTemplate? {
        if let draft = drafts[selection] { return draft }
        switch selection {
        case .assets, .twitch: return nil
        case .starter(let kind): return .starter(kind)
        case .saved(let id): return library.templates.first { $0.id == id }
        }
    }

    private func save(_ draft: LayoutTemplate, asCopy: Bool) throws {
        var template = draft
        if asCopy { template.id = UUID() }
        try library.save(template)
        let saved = Selection.saved(template.id)
        drafts[saved] = nil
        selection = saved
    }

    private func remove(_ id: UUID) throws {
        try library.remove(id)
        drafts[.saved(id)] = nil
        selection = .starter(.note)
    }

    private func icon(for kind: LayoutTemplate.Kind) -> String {
        switch kind {
        case .note: "note.text"
        case .receipt: "list.bullet.rectangle"
        case .photo: "photo"
        case .research: "magnifyingglass"
        case .news: "newspaper"
        case .invoice: "doc.plaintext"
        case .custom: "square.stack"
        }
    }
}
