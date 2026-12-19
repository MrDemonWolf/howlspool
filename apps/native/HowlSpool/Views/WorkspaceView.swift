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
    @State private var drafts = Dictionary(uniqueKeysWithValues: LayoutTemplate.Kind.allCases.map {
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
            detail.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sheet(isPresented: $showPrinters, onDismiss: finishPrinterSetup) {
            PrinterSetupView(printer: printer, testPrint: {
                testRequested = true
                showPrinters = false
            })
        }
        .sheet(item: $review) { job in
            PrintReviewView(job: job, printer: printer) {
                review = nil
                printer.printRows(job.raster.rows)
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
        .onDisappear { stopTwitch() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)) { _ in
            stopTwitch()
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                Section("Tools") {
                    Label("Assets", systemImage: "photo.on.rectangle")
                        .tag(Selection.assets)
                    Label("Twitch Prints", systemImage: "bolt.horizontal.circle")
                        .tag(Selection.twitch)
                }
                Section("Starter templates") {
                    ForEach(LayoutTemplate.Kind.allCases) { kind in
                        Label(kind.title, systemImage: icon(for: kind))
                            .tag(Selection.starter(kind))
                    }
                }
                if !library.templates.isEmpty {
                    Section("Saved templates") {
                        ForEach(library.templates) { template in
                            Label(template.name, systemImage: icon(for: template.kind))
                                .tag(Selection.saved(template.id))
                        }
                    }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Label(printer.status, systemImage: printer.isPrinting ? "printer.fill" : "printer")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("printerStatus")
                if printer.isPrinting {
                    Button("Stop Sending", role: .destructive) {
                        printer.cancel()
                        stopTwitch()
                    }
                }
                if twitch.isBusy || twitch.isListening {
                    Button("Stop Twitch") { stopTwitch() }
                }
                Button("Printer Setup…") { showPrinters = true }
                    .disabled(printer.isPrinting)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13)
        }
        .frame(width: 192)
        .background(Color(nsColor: .controlBackgroundColor))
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
                    canPrint: printer.canPrint,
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

    private func stopTwitch() {
        twitch.stop()
        rules.stop()
    }

    private func finishPrinterSetup() {
        printer.stopScan()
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
