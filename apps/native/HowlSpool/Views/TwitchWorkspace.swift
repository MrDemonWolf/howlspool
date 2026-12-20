//
//  TwitchWorkspace.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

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
    @State private var showDeveloperSetup = false
    @State private var pendingReview: Review?
    @State private var issue: String?
    @State private var pane = Pane.ticket

    private enum Pane { case ticket, preview, connection, approvals }
    private var active: Bool { connection.isBusy || connection.isListening }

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
            let compact = geometry.size.width < 680
            VStack(spacing: 0) {
                header(compact: compact)
                Divider()
                switch pane {
                case .connection:
                    settings { connectionSettings }
                        .onAppear(perform: connection.restoreSavedSignIn)
                case .approvals:
                    settings { approvals }
                case .preview where compact:
                    samplePane
                case .ticket, .preview:
                    HStack(spacing: 0) {
                        settings { ticketSettings(compact: compact) }
                            .frame(width: compact ? nil : min(520, geometry.size.width * 0.52))
                        if !compact {
                            Divider()
                            samplePane
                        }
                    }
                }
            }
            .onChange(of: compact) { _, narrow in
                if !narrow, pane == .preview { pane = .ticket }
            }
        }
        .task(id: sampleInput) { await updateSample(sampleInput) }
        .sheet(item: $pendingReview) { review in
            let available = review.ticketID.map { id in
                rules.isArmed && rules.pending.contains { $0.id == id }
            } ?? true
            PrintReviewView(job: review.job, printer: printer, canSend: available) { options in
                printReview(review, options: options)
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

    private func header(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("Twitch Prints").font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                connectionBadge.help(connection.status)
                Spacer(minLength: 0)
                if pane != .connection {
                    let stop = compact ? "Stop" : "Stop Listening"
                    let cancel = compact ? "Cancel" : "Cancel Sign-in"
                    Button(action: stopListening) {
                        SetupActionLabel(title: connection.isSigningIn ? cancel : stop,
                                         alternatives: [cancel, stop], systemImage: connection.isSigningIn ? "xmark" : "stop.fill")
                    }
                    .accessibilityLabel(connection.isSigningIn ? "Cancel Twitch sign-in" : "Stop Listening")
                    .disabled(!active)
                    .opacity(active ? 1 : 0)
                    .accessibilityHidden(!active)
                }
                if pane == .ticket || pane == .preview {
                    Button("Review Test Print…", systemImage: "printer") { reviewSample() }
                        .buttonStyle(.borderedProminent)
                        .fixedSize()
                        .keyboardShortcut("p", modifiers: .command)
                        .disabled(!printer.isIdle || samplePreview == nil || shownSample != sampleInput)
                        .help("Review a sample ticket and choose a printer before sending")
                }
            }
            .frame(minHeight: 28)
            Picker("Twitch pane", selection: $pane) {
                Text("Ticket").tag(Pane.ticket)
                if compact { Text("Preview").tag(Pane.preview) }
                Text("Connection").tag(Pane.connection)
                Text("Approvals (\(rules.pending.count))").tag(Pane.approvals)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: compact ? .infinity : 370)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private func settings(@ViewBuilder content: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16, content: content)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 560, alignment: .leading)
                .padding(20)
                .frame(maxWidth: .infinity, alignment: pane == .connection ? .top : .leading)
        }
    }

    private var connectionBadge: SetupStatus {
        if connection.isListening {
            return SetupStatus(title: "Listening", systemImage: "dot.radiowaves.left.and.right", tone: .success)
        }
        if connection.isBusy {
            return SetupStatus(title: connection.isSigningIn ? "Signing in" : "Connecting",
                               systemImage: "clock", tone: .info)
        }
        if connection.hasSavedSignIn {
            return SetupStatus(title: "Saved", systemImage: "checkmark.circle", tone: .info)
        }
        return SetupStatus(title: "Offline", systemImage: "bolt.slash")
    }

    @ViewBuilder private var approvals: some View {
        if let intakeIssue = rules.intakeIssue {
            Label(intakeIssue, systemImage: "exclamationmark.circle").font(.callout)
        }
        if rules.pending.isEmpty {
            ContentUnavailableView("No tickets waiting", systemImage: "tray", description: Text(
                connection.isListening ? "New tickets will appear here for review." : "Enable an event in Ticket, then connect to Twitch in Connection."
            ))
        } else {
            Text("Review each ticket before printing. Tickets expire after two minutes.")
                .foregroundStyle(.secondary)
            ForEach(rules.pending) { ticket in
                Divider()
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ticket.heading).font(.headline)
                        Text(ticket.body).font(.callout).lineLimit(3)
                    }
                    Spacer()
                    Button("Reject", role: .destructive) { rules.discard(ticket.id) }
                    Button("Review…") { reviewTicket(ticket) }
                        .disabled(!printer.isIdle)
                }
                .accessibilityElement(children: .contain)
            }
        }
    }

    private var connectionAction: (title: String, icon: String, run: () -> Void) {
        if connection.isSigningIn { return ("Cancel Sign-in", "xmark.circle", stopListening) }
        if active { return ("Stop Listening", "stop.fill", stopListening) }
        if connection.hasSavedSignIn { return ("Start Listening", "play.fill", startListening) }
        if connection.signInCodeExpired { return ("Get a New Code", "arrow.clockwise", connection.signIn) }
        return ("Connect with Twitch", "link", connection.signIn)
    }

    @ViewBuilder private var connectionSettings: some View {
        @Bindable var connection = connection
        let action = connectionAction
        let enabled = TwitchEventKind.allCases.filter { rules.rule(for: $0).enabled }
        let canStart = connection.hasSavedSignIn ? rules.ledgerIssue == nil && !enabled.isEmpty : connection.canSignIn
        SetupCard {
            SetupHeader(title: "Twitch connection",
                        subtitle: "HowlSpool reads Channel Points, Bits and subscriptions. You approve each ticket before it prints.",
                        systemImage: "dot.radiowaves.left.and.right")
            Button(role: connection.isSigningIn ? .cancel : nil, action: action.run) {
                SetupActionLabel(
                    title: action.title,
                    alternatives: ["Connect with Twitch", "Get a New Code", "Cancel Sign-in", "Start Listening", "Stop Listening"],
                    systemImage: action.icon
                )
            }
            .buttonStyle(.borderedProminent)
            .tint(active ? Color(nsColor: .secondaryLabelColor) : .accentColor)
            .controlSize(.large)
            .disabled(!active && !canStart)
            .accessibilityIdentifier("twitchConnectionAction")
            .frame(maxWidth: .infinity)

            Text(connection.status)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
                .frame(maxWidth: .infinity)
                .help(connection.status)
                .accessibilityIdentifier("twitchConnectionStatus")
            HStack {
                Link("Manage Twitch Connections", destination: URL(string: "https://www.twitch.tv/settings/connections")!)
                    .help("Choose Disconnect under Other Connections to revoke access on Twitch")
                Spacer()
                Button("Unlink", role: .destructive) {
                    connection.unlink()
                    rules.stop()
                }
                .disabled(!connection.hasSavedSignIn || connection.isBusy)
                .help("Remove saved Twitch credentials from this Mac")
                .accessibilityIdentifier("twitchUnlinkButton")
            }
            .controlSize(.small)
            .font(.callout)
            if let code = connection.signInCode, connection.isSigningIn {
                TwitchDeviceCodeView(code: code.user_code, activationURL: code.verification_uri,
                                     expiresAt: connection.signInCodeExpiresAt)
                    .id(code.user_code)
            }
            if connection.hasSavedSignIn && !connection.isSigningIn {
                Divider()
                if let issue = rules.ledgerIssue {
                    Label(issue, systemImage: "exclamationmark.triangle")
                        .fixedSize(horizontal: false, vertical: true)
                }
                if enabled.isEmpty {
                    Button("Choose Events in Ticket", systemImage: "slider.horizontal.3") { pane = .ticket }
                        .buttonStyle(.link)
                } else {
                    Text("Enabled events").font(.headline)
                    Text(enabled.map(\.title).formatted(.list(type: .and)))
                        .foregroundStyle(.secondary)
                }
                Text("Unlink removes credentials from this Mac. To revoke access, choose Disconnect under Other Connections on Twitch.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }

        if TwitchConnection.bundledClientID == nil {
            SetupCard {
                DisclosureGroup("Developer Setup", isExpanded: $showDeveloperSetup) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Public client ID").font(.callout.weight(.medium))
                        TextField("Public client ID", text: $connection.clientID, prompt: Text("From the Twitch Developer Console"))
                            .disabled(active)
                        Link("Register a public Twitch app", destination: URL(string: "https://dev.twitch.tv/console/apps")!)
                    }
                    .padding(.top, 8)
                }
                if !connection.canSignIn {
                    Text("Enter a public Client ID here to enable sign-in.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }

        if !active, !connection.hasSavedSignIn, let samplePreview, shownSample == sampleInput {
            SetupCard {
                HStack {
                    Text("Sample ticket").font(.headline)
                    Spacer()
                    Text(event.title).font(.callout).foregroundStyle(.secondary)
                }
                Image(samplePreview.image, scale: 1, label: Text(samplePreview.transcript))
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 260, maxHeight: 110)
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(Color(nsColor: .underPageBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func stopListening() {
        connection.stop()
        rules.stop()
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

    @ViewBuilder private func ticketSettings(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Event").font(.headline)
            HStack {
                Picker("Event", selection: $event) {
                    ForEach(TwitchEventKind.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                Toggle("Enabled", isOn: ruleField(\.enabled))
                    .toggleStyle(.switch).controlSize(.small)
                    .accessibilityLabel("Enable \(event.title)")
                    .disabled(active)
            }
            Text(active ? "Stop listening to edit event rules." : "Preview and test offline. Enable this event for live tickets.")
                .font(.callout).foregroundStyle(.secondary)
        }
        if compact, let sampleIssue, shownSample == sampleInput {
            Label(sampleIssue, systemImage: "exclamationmark.triangle")
                .font(.callout)
        }
        ruleSettings.id(event).disabled(active)
    }

    @ViewBuilder private var ruleSettings: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Ticket layout").font(.headline)
            Picker("Ticket layout", selection: Binding(
                get: { rules.rule(for: event).layout ?? .classic },
                set: { ruleField(\.layout).wrappedValue = $0 }
            )) {
                ForEach(StreamTicketLayout.Style.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
        }
        let styles = library.templates.filter { $0.kind != .custom }
        if styles.isEmpty {
            Text("Save a template such as a Note to reuse its fonts, artwork, darkness and padding here.")
                .font(.callout).foregroundStyle(.secondary)
        } else {
            Picker("Saved style", selection: Binding(
                get: { styles.first { $0.id == rules.rule(for: event).styleID }?.id },
                set: { ruleField(\.styleID).wrappedValue = $0 }
            )) {
                Text("Layout defaults").tag(nil as UUID?)
                ForEach(styles) { Text($0.name).tag(Optional($0.id)) }
            }
            .help("Use the template’s fonts, artwork, darkness and padding. Ticket text stays separate.")
        }
        VStack(alignment: .leading, spacing: 6) {
            Text("Headline").font(.callout.weight(.medium))
            TextField("Headline", text: ruleField(\.heading), prompt: Text(event.title))
        }
        VStack(alignment: .leading, spacing: 6) {
            Text("Footer").font(.callout.weight(.medium))
            TextField("Footer", text: ruleField(\.footer), prompt: Text("Optional"))
        }
        Divider()
        if event == .channelPoints {
            VStack(alignment: .leading, spacing: 6) {
                Text("Reward ID").font(.callout.weight(.medium))
                TextField("Reward ID", text: ruleField(\.rewardID), prompt: Text("All custom rewards"))
            }
        }
        if event.usesMinimum {
            HStack {
                Text(minimumLabel)
                TextField(minimumLabel, value: ruleField(\.minimum), format: .number.grouping(.never))
                    .frame(width: 90)
            }
        }
        Toggle("Show viewer name", isOn: ruleField(\.includeViewer))
        if event.includesText {
            Toggle("Include viewer message in review", isOn: ruleField(\.includeViewerText))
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
        let event = event
        return Binding(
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
        guard printer.isIdle, shownSample == sampleInput, let samplePreview else { return }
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

    private func printReview(_ review: Review, options: PrintOptions) {
        guard printer.canPrint else { return }
        pendingReview = nil
        if let id = review.ticketID, rules.claim(id) == nil {
            issue = rules.intakeIssue ?? "This ticket expired or is no longer available to print."
            return
        }
        printer.printRows(review.job.raster.rows, options: options)
    }
}
