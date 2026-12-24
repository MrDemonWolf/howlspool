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

    private typealias Selection = WorkspaceSidebar.Selection

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var selection: Selection? = .starter(.note)
    @State private var starterChoices: [LayoutTemplate.Kind: UUID] = [:]
    @State private var editorPane: TemplateEditor.EditorPane = .edit
    @State private var showPrinters = false
    @State private var testRequested = false
    @State private var review: PrintReview?
    @State private var testIssue: String?

    var body: some View {
        let nextExpiry = rules.pending.map(\.expiresAt).min()
        let editedIDs = library.editedIDs
        let editedKinds = Set(library.starters.lazy.filter { editedIDs.contains($0.id) }.map(\.kind))
        NavigationSplitView(columnVisibility: $columnVisibility) {
            WorkspaceSidebar(selection: $selection, showPrinters: $showPrinters,
                             library: library, editedKinds: editedKinds, editedIDs: editedIDs,
                             printer: printer, pendingCount: rules.pending.count)
                .frame(width: WorkspaceSidebar.width)
                .navigationSplitViewColumnWidth(WorkspaceSidebar.width)
                .toolbar(removing: .sidebarToggle)
        } detail: {
            VStack(spacing: 0) {
                detail
                    .transaction(value: selection) { $0.disablesAnimations = true }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if printer.isPrinting || printer.lastResult != nil {
                    Divider()
                    printStatus
                }
            }
            .navigationTitle("HowlSpool")
            .toolbar {
                // The detail toolbar stays wide enough for the toggle throughout a collapse.
                ToolbarItem(placement: .navigation) {
                    Button("Toggle Sidebar", systemImage: "sidebar.leading") {
                        columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
                    }
                    .labelStyle(.iconOnly)
                    .help("Toggle Sidebar")
                    .accessibilityIdentifier("sidebarToggleButton")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Reprint Last Job…", systemImage: "printer") {
                        review = printer.lastPrintReview
                    }
                    .disabled(printer.lastPrintReview == nil || !printer.isIdle)
                    .help("Review the last print from this session")
                }
                if selection != .twitch && (twitch.isBusy || twitch.isListening) {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Stop Twitch", systemImage: "stop.circle", action: stopTwitch)
                            .labelStyle(.titleAndIcon)
                    }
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
                printer.print(job, options: options)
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
                if !rules.isArmed { twitch.stop() }
            } else {
                rules.stop()
            }
        }
        .onChange(of: rules.ledgerIssue) { _, issue in
            if issue != nil { twitch.stop() }
        }
        .task(id: nextExpiry) {
            guard let expiry = nextExpiry else { return }
            do { try await Task.sleep(for: .seconds(max(0, expiry.timeIntervalSinceNow))) }
            catch { return }
            rules.prune(now: max(.now, expiry))
        }
        .onDisappear(perform: stopActivity)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)) { _ in
            stopActivity()
        }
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
            let draft = Binding(
                get: { library[draft: initial] },
                set: { library[draft: initial] = $0 }
            )
            TemplateEditor(
                draft: draft,
                pane: $editorPane,
                isSaved: selection == .saved(initial.id),
                saveIssue: library.loadIssue,
                canReview: printer.isIdle,
                assets: assets,
                save: { self.selection = .saved(try library.save($0, asCopy: $1)) },
                remove: {
                    try library.remove(initial.id)
                    self.selection = .starter(.note)
                },
                review: { review = PrintReview(title: draft.wrappedValue.name, raster: $0) },
                presetPicker: presetPicker(for: selection, initial: initial)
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
        switch selection {
        case .assets, .twitch: return nil
        case .starter(let kind):
            return library.starters.first { $0.kind == kind && $0.id == starterChoices[kind] }
                ?? library.starters.first { $0.kind == kind }
        case .saved(let id): return library.templates.first { $0.id == id }
        }
    }

    private func presetPicker(for selection: Selection, initial: LayoutTemplate) -> TemplateEditor.PresetPicker? {
        guard case .starter(let kind) = selection else { return nil }
        return TemplateEditor.PresetPicker(
            options: library.starters.filter { $0.kind == kind },
            selection: Binding(get: { starterChoices[kind] ?? initial.id }, set: { starterChoices[kind] = $0 })
        )
    }
}
