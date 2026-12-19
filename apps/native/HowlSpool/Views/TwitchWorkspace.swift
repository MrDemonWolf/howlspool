import SwiftUI

struct TwitchWorkspace: View {
    let rules: TwitchRules
    let connection: TwitchConnection
    let library: TemplateLibrary
    let printer: PrinterController

    @State private var event: TwitchEventKind = .channelPoints
    @State private var samplePreview: LayoutRaster?
    @State private var sampleIssue: String?
    @State private var shownSample: TicketInput?
    @State private var pendingReview: Review?
    @State private var issue: String?
    @State private var previewTab = false

    private struct TicketInput: Equatable, Sendable {
        let heading: String
        let body: String
        let layout: StreamTicketLayout.Style
        let savedStyle: LayoutTemplate?

        func render() throws -> LayoutRaster {
            try StreamTicketLayout.render(heading: heading, body: body, layout: layout, style: savedStyle)
        }
    }

    private struct Review: Identifiable {
        let job: PrintReview
        let ticketID: UUID?
        var id: UUID { job.id }
    }

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 700
            VStack(spacing: 0) {
                HStack {
                    Text("Twitch Prints").font(.title2.weight(.semibold))
                    Spacer()
                    Button("Review Test Print…", systemImage: "printer") { reviewSample() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!printer.canPrint || samplePreview == nil || shownSample != sampleInput)
                        .help(printer.canPrint ? "Review one copy using sample event data" : "Choose a printer in Printer Setup")
                }
                .padding(16)
                if compact {
                    Picker("Twitch pane", selection: $previewTab) {
                        Text("Settings").tag(false)
                        Text("Preview").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
                Divider()
                if compact {
                    if previewTab { samplePane } else { settings }
                } else {
                    HStack(spacing: 0) {
                        settings.frame(width: geometry.size.width * 0.56)
                        Divider()
                        samplePane
                    }
                }
            }
        }
        .task(id: sampleInput) { await updateSample(sampleInput) }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                if rules.pending.contains(where: { $0.expiresAt <= .now }) { rules.prune() }
            }
        }
        .sheet(item: $pendingReview) { review in
            let available = review.ticketID.map { id in
                rules.isArmed && rules.pending.contains { $0.id == id }
            } ?? true
            PrintReviewView(job: review.job, printer: printer, canSend: available) {
                printReview(review)
            }
        }
        .alert("Twitch Prints", isPresented: Binding(
            get: { issue != nil }, set: { if !$0 { issue = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(issue ?? "")
        }
    }

    private var settings: some View {
        Form {
            connectionSettings
            Section("Event rule") {
                Picker("Event", selection: $event) {
                    ForEach(TwitchEventKind.allCases) { Text($0.title).tag($0) }
                }
                ruleSettings
                    .disabled(connection.isBusy || connection.isListening)
                if connection.isBusy || connection.isListening {
                    Text("Stop listening to edit event rules.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Waiting for approval") {
                if let intakeIssue = rules.intakeIssue {
                    Label(intakeIssue, systemImage: "exclamationmark.circle").font(.callout)
                }
                if rules.pending.isEmpty {
                    Text("New tickets appear here while Twitch is listening.").foregroundStyle(.secondary)
                }
                ForEach(rules.pending) { ticket in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ticket.heading).font(.headline)
                        Text(ticket.body).font(.callout).lineLimit(3)
                        HStack {
                            Button("Review…") { reviewTicket(ticket) }
                                .disabled(!printer.canPrint)
                            Button("Reject", role: .destructive) { rules.discard(ticket.id) }
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var connectionSettings: some View {
        @Bindable var connection = connection
        return Section("Connection") {
            TextField("Public client ID", text: $connection.clientID)
                .disabled(connection.isBusy || connection.isListening)
            DisclosureGroup("Twitch app setup") {
                LabeledContent("Redirect URL", value: TwitchConnection.redirectURI)
                    .textSelection(.enabled)
                if let url = URL(string: "https://dev.twitch.tv/console/apps") {
                    Link("Twitch Developer Console", destination: url)
                }
            }
            Text(connection.status)
                .font(.callout)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("twitchConnectionStatus")
            HStack {
                if connection.isBusy || connection.isListening {
                    Button("Stop Listening") {
                        connection.stop()
                        rules.stop()
                    }
                } else {
                    Button("Connect Twitch") {
                        startListening()
                    }
                    .disabled(connection.clientID.trimmingCharacters(in: .whitespaces).isEmpty ||
                              !rules.rules.values.contains(where: \.enabled))
                }
                Button("Unlink", role: .destructive) {
                    connection.unlink()
                    rules.stop()
                }
                .disabled(connection.isBusy)
            }
            Text("Enable an event to connect. Sample previews and test prints work offline.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func startListening() {
        connection.start(scopes: rules.requiredScopes, subscriptions: { [weak rules] broadcaster in
            rules?.subscriptions(broadcasterID: broadcaster) ?? []
        }, onEvent: { [weak connection, weak rules] notification in
            guard let connection, let rules, connection.isListening, let broadcaster = connection.broadcasterID else { return }
            rules.arm(broadcasterID: broadcaster)
            rules.ingest(notification)
            if !rules.isArmed { connection.stop() }
        })
    }

    private var ruleSettings: some View {
        Group {
            Toggle("Enable this event", isOn: ruleField(\.enabled))
            if event == .channelPoints {
                TextField("Reward ID (optional)", text: ruleField(\.rewardID))
            }
            if event.usesMinimum {
                TextField(minimumLabel, value: ruleField(\.minimum), format: .number.grouping(.never))
            }
            Picker("Ticket layout", selection: Binding(
                get: { rules.rule(for: event).layout ?? .classic },
                set: { ruleField(\.layout).wrappedValue = $0 }
            )) {
                ForEach(StreamTicketLayout.Style.allCases) { Text($0.title).tag($0) }
            }
            Picker("Fonts and artwork", selection: ruleField(\.styleID)) {
                Text("Use layout defaults").tag(nil as UUID?)
                ForEach(library.templates.filter { $0.kind != .custom }) {
                    Text($0.name).tag(Optional($0.id))
                }
            }
            TextField("Custom headline (optional)", text: ruleField(\.heading))
            TextField("Footer (optional)", text: ruleField(\.footer))
            Toggle("Show viewer name", isOn: ruleField(\.includeViewer))
            if event.includesText {
                Toggle("Include viewer message in review", isOn: ruleField(\.includeViewerText))
            }
        }
    }

    private var minimumLabel: String {
        switch event {
        case .automaticReward: "Minimum Channel Points"
        case .bits: "Minimum Bits"
        case .giftSubscriptions: "Minimum gifts"
        case .raid: "Minimum viewers"
        default: "Minimum count"
        }
    }

    private var samplePane: some View {
        PreviewPane(
            raster: samplePreview,
            issue: sampleIssue,
            isUpdating: shownSample != sampleInput,
            title: "Sample Ticket"
        )
    }

    private var sampleInput: TicketInput { input(for: rules.sample(event)) }

    private func input(for ticket: TwitchTicket) -> TicketInput {
        let body = [ticket.body, ticket.footer].filter { !$0.isEmpty }.joined(separator: "\n")
        return TicketInput(
            heading: ticket.heading,
            body: body,
            layout: ticket.layout ?? .classic,
            savedStyle: library.templates.first { $0.id == ticket.styleID }
        )
    }

    private func ruleField<Value>(_ keyPath: WritableKeyPath<TwitchRule, Value>) -> Binding<Value> {
        Binding(
            get: { rules.rule(for: event)[keyPath: keyPath] },
            set: { value in
                var rule = rules.rule(for: event)
                rule[keyPath: keyPath] = value
                rules.setRule(rule, for: event)
            }
        )
    }

    private func updateSample(_ input: TicketInput) async {
        let result = await Task.detached(priority: .userInitiated) { Result { try input.render() } }.value
        guard !Task.isCancelled, sampleInput == input else { return }
        shownSample = input
        switch result {
        case .success(let raster):
            samplePreview = raster
            sampleIssue = nil
        case .failure(let error):
            samplePreview = nil
            sampleIssue = error.localizedDescription
        }
    }

    private func reviewSample() {
        guard printer.canPrint, shownSample == sampleInput, let samplePreview else { return }
        pendingReview = Review(job: PrintReview(title: "Twitch Test Print", raster: samplePreview), ticketID: nil)
    }

    private func reviewTicket(_ ticket: TwitchTicket) {
        do {
            let raster = try input(for: ticket).render()
            pendingReview = Review(job: PrintReview(title: ticket.heading, raster: raster), ticketID: ticket.id)
        } catch {
            issue = error.localizedDescription
        }
    }

    private func printReview(_ review: Review) {
        guard printer.canPrint else { return }
        pendingReview = nil
        if let id = review.ticketID, rules.claim(id) == nil {
            issue = rules.intakeIssue ?? "This ticket expired or is no longer available to print."
            return
        }
        printer.printRows(review.job.raster.rows)
    }
}
