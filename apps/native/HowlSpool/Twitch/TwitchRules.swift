//
//  TwitchRules.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Observation

enum TwitchEventKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case channelPoints = "channel.channel_points_custom_reward_redemption.add"
    case automaticReward = "channel.channel_points_automatic_reward_redemption.add"
    case bits = "channel.bits.use"
    case subscription = "channel.subscribe"
    case resubscription = "channel.subscription.message"
    case giftSubscriptions = "channel.subscription.gift"
    case raid = "channel.raid"

    static var signInScopes: Set<String> { Set(allCases.compactMap(\.scope)) }

    var id: Self { self }
    var title: String {
        switch self {
        case .channelPoints: "Channel Points"
        case .automaticReward: "Automatic Reward"
        case .bits: "Bits"
        case .subscription: "New Subscription"
        case .resubscription: "Resubscription"
        case .giftSubscriptions: "Gift Subscriptions"
        case .raid: "Incoming Raid"
        }
    }

    var usesMinimum: Bool {
        switch self {
        case .automaticReward, .bits, .giftSubscriptions, .raid: true
        default: false
        }
    }

    var includesText: Bool {
        switch self {
        case .channelPoints, .automaticReward, .bits, .resubscription: true
        default: false
        }
    }

    fileprivate var scope: String? {
        switch self {
        case .channelPoints, .automaticReward: "channel:read:redemptions"
        case .bits: "bits:read"
        case .subscription, .resubscription, .giftSubscriptions: "channel:read:subscriptions"
        case .raid: nil
        }
    }

    fileprivate var version: String { self == .automaticReward ? "2" : "1" }
}

struct TwitchRule: Codable, Equatable, Sendable {
    var enabled = false
    var rewardID = ""
    var minimum = 1
    var includeViewer = false
    var includeViewerText = false
    var heading = ""
    var footer = ""
    var styleID: UUID?
    var layout: StreamTicketLayout.Style?
}

struct TwitchSubscription: Encodable, Equatable, Sendable {
    let type: String
    let version: String
    let condition: [String: String]
}

struct TwitchNotification: Sendable {
    let messageID: String
    let sentAt: Date
    let type: String
    let version: String
    let event: TwitchEventPayload
}

struct TwitchEventPayload: Decodable, Sendable {
    struct Reward: Decodable, Sendable {
        var id: String?
        var title: String?
        var type: String?
        var channelPoints: Int?

        enum CodingKeys: String, CodingKey {
            case id, title, type
            case channelPoints = "channel_points"
        }
    }

    struct Message: Decodable, Sendable {
        var text: String?
    }

    var id: String?
    var type: String?
    var status: String?
    var userID: String?
    var userName: String?
    var broadcasterID: String?
    var toBroadcasterID: String?
    var fromBroadcasterID: String?
    var fromBroadcasterName: String?
    var userInput: String?
    var reward: Reward?
    var message: Message?
    var bits: Int?
    var viewers: Int?
    var total: Int?
    var cumulativeMonths: Int?
    var isGift: Bool?
    var isAnonymous: Bool?

    enum CodingKeys: String, CodingKey {
        case id, type, status, reward, message, bits, viewers, total
        case userID = "user_id"
        case userName = "user_name"
        case broadcasterID = "broadcaster_user_id"
        case toBroadcasterID = "to_broadcaster_user_id"
        case fromBroadcasterID = "from_broadcaster_user_id"
        case fromBroadcasterName = "from_broadcaster_user_name"
        case userInput = "user_input"
        case cumulativeMonths = "cumulative_months"
        case isGift = "is_gift"
        case isAnonymous = "is_anonymous"
    }
}

struct TwitchTicket: Identifiable, Equatable, Sendable {
    let id = UUID()
    let kind: TwitchEventKind
    let heading: String
    let body: String
    let footer: String
    let styleID: UUID?
    let layout: StreamTicketLayout.Style?
    let expiresAt: Date
    fileprivate var redemptionKey: String?
    fileprivate var viewerKey: String?
}

@MainActor
@Observable
final class TwitchRules {
    private static let rewardUpdate = "channel.channel_points_custom_reward_redemption.update"
    private static let rulesKey = "howlspool.twitch.rules"
    private static let deliveryKey = "howlspool.twitch.delivery-ledger"
    private static let limit = 2048

    private(set) var rules: [TwitchEventKind: TwitchRule]
    private(set) var pending: [TwitchTicket] = []
    private(set) var isArmed = false
    private(set) var intakeIssue: String?
    private(set) var ledgerIssue: String?

    @ObservationIgnored private let preferences: UserDefaults?
    @ObservationIgnored private var broadcasterID: String?
    @ObservationIgnored private var ledger = Ledger()
    @ObservationIgnored private var savedLedger: Data?
    @ObservationIgnored private var lastRule: [TwitchEventKind: Date] = [:]
    @ObservationIgnored private var lastViewer: [String: Date] = [:]
    @ObservationIgnored private var printedRule: [TwitchEventKind: Date] = [:]
    @ObservationIgnored private var printedViewer: [String: Date] = [:]

    private struct Ledger: Codable {
        var observed: [String: Date] = [:]
        var claimed: [Date] = []
    }

    init(preferences: UserDefaults? = .standard) {
        self.preferences = preferences
        rules = preferences?.data(forKey: Self.rulesKey)
            .flatMap { try? JSONDecoder().decode([TwitchEventKind: TwitchRule].self, from: $0) } ?? [:]
        guard let stored = preferences?.object(forKey: Self.deliveryKey) else { return }
        guard let data = stored as? Data,
              let history = try? JSONDecoder().decode(Ledger.self, from: data) else {
            pauseForLedgerIssue()
            return
        }
        ledger = history
        savedLedger = data
    }

    var requiredScopes: Set<String> {
        Set(TwitchEventKind.allCases.filter { rule(for: $0).enabled }.compactMap(\.scope))
    }

    func rule(for kind: TwitchEventKind) -> TwitchRule {
        rules[kind, default: TwitchRule()]
    }

    func setRule(_ value: TwitchRule, for kind: TwitchEventKind) {
        guard rule(for: kind) != value else { return }
        rules[kind] = value
        pending.removeAll { $0.kind == kind }
        if let data = try? JSONEncoder().encode(rules) {
            preferences?.set(data, forKey: Self.rulesKey)
        }
    }

    func subscriptions(broadcasterID: String) -> [TwitchSubscription] {
        guard !broadcasterID.isEmpty else { return [] }
        return TwitchEventKind.allCases.flatMap { kind -> [TwitchSubscription] in
            let rule = rule(for: kind)
            guard rule.enabled else { return [] }
            var condition = [kind == .raid ? "to_broadcaster_user_id" : "broadcaster_user_id": broadcasterID]
            let reward = rule.rewardID.trimmingCharacters(in: .whitespacesAndNewlines)
            if kind == .channelPoints && !reward.isEmpty { condition["reward_id"] = reward }
            let add = TwitchSubscription(type: kind.rawValue, version: kind.version, condition: condition)
            if kind == .channelPoints {
                return [add, TwitchSubscription(type: Self.rewardUpdate, version: "1", condition: condition)]
            }
            return [add]
        }
    }

    func arm(broadcasterID: String? = nil) {
        guard !isArmed, ledgerIssue == nil else { return }
        self.broadcasterID = broadcasterID
        intakeIssue = nil
        isArmed = true
    }

    func stop() {
        isArmed = false
        broadcasterID = nil
        pending.removeAll()
    }

    func discard(_ id: UUID) {
        pending.removeAll { $0.id == id }
    }

    func prune(now: Date = .now) {
        pending.removeAll { $0.expiresAt <= now }
    }

    /// Call only when the printer is ready to dispatch this reviewed raster.
    func claim(_ id: UUID, now: Date = .now) -> TwitchTicket? {
        prune(now: now)
        guard isArmed, let ticket = pending.first(where: { $0.id == id }) else { return nil }
        ledger.claimed.removeAll { now.timeIntervalSince($0) >= 3600 }
        guard ledger.claimed.count < 15,
              ledger.claimed.filter({ now.timeIntervalSince($0) < 60 }).count < 3 else {
            intakeIssue = "Twitch print limit reached. This ticket remains available until it expires."
            return nil
        }
        printedViewer = printedViewer.filter { now.timeIntervalSince($0.value) < 60 }
        guard printedRule[ticket.kind].map({ now.timeIntervalSince($0) >= 30 }) != false,
              ticket.viewerKey.flatMap({ printedViewer[$0] }) == nil else {
            intakeIssue = "This event is still on cooldown. The ticket remains available until it expires."
            return nil
        }
        ledger.claimed.append(now)
        guard persistLedger() else { return nil }
        printedRule[ticket.kind] = now
        if let viewer = ticket.viewerKey { printedViewer[viewer] = now }
        discard(id)
        intakeIssue = nil
        return ticket
    }

    func ingest(_ notification: TwitchNotification, now: Date = .now) {
        prune(now: now)
        let age = now.timeIntervalSince(notification.sentAt)
        let event = notification.event
        let incomingBroadcaster = event.toBroadcasterID ?? event.broadcasterID
        guard isArmed, (broadcasterID == nil || broadcasterID == incomingBroadcaster),
              (-30...600).contains(age), let messageID = Self.identifier(notification.messageID) else { return }

        let kind: TwitchEventKind
        let isUpdate = notification.type == Self.rewardUpdate
        if isUpdate {
            guard notification.version == "1", event.status == "canceled" else { return }
            kind = .channelPoints
        } else {
            guard let mapped = TwitchEventKind(rawValue: notification.type), mapped.version == notification.version else { return }
            kind = mapped
        }
        let rule = rule(for: kind)
        guard rule.enabled else { return }

        var redemptionKey: String?
        if kind == .channelPoints || kind == .automaticReward {
            guard let redemptionID = Self.identifier(event.id) else { return }
            redemptionKey = "\(kind.rawValue):\(redemptionID)"
        }
        if kind == .channelPoints {
            let selected = rule.rewardID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard selected.isEmpty || selected == event.reward?.id else { return }
        }

        ledger.observed = ledger.observed.filter { now.timeIntervalSince($0.value) < 900 }
        let messageKey = "message:\(messageID)"
        guard ledger.observed[messageKey] == nil else { return }
        if let redemptionKey {
            if !isUpdate && ledger.observed[redemptionKey] != nil { return }
        }
        let keys = [messageKey, redemptionKey].compactMap { $0 }
        let newCount = keys.filter { ledger.observed[$0] == nil }.count
        guard ledger.observed.count + newCount <= Self.limit else {
            stop()
            intakeIssue = "Twitch intake paused after too many events. Wait for the recent-event window to clear."
            return
        }
        for key in keys { ledger.observed[key] = now }
        guard persistLedger() else { return }

        if let redemptionKey, isUpdate {
            pending.removeAll { $0.redemptionKey == redemptionKey }
            return
        }
        guard pending.count < 5 else {
            intakeIssue = "Twitch queue is full. New events won’t be queued."
            return
        }
        let viewer = Self.identifier(event.fromBroadcasterID ?? event.userID) ?? "anonymous"
        lastViewer = lastViewer.filter { now.timeIntervalSince($0.value) < 60 }
        guard lastViewer[viewer] == nil,
              lastRule[kind].map({ now.timeIntervalSince($0) >= 30 }) != false,
              let details = Self.describe(kind, event: event, rule: rule) else { return }

        let expiry = min(now.addingTimeInterval(120), notification.sentAt.addingTimeInterval(600))
        guard expiry > now else { return }
        pending.append(makeTicket(kind, rule: rule, details: details, expiresAt: expiry,
                                  redemptionKey: redemptionKey, viewerKey: viewer))
        lastRule[kind] = now
        lastViewer[viewer] = now
        intakeIssue = nil
    }

    func sample(_ kind: TwitchEventKind) -> TwitchTicket {
        let detail: String = switch kind {
        case .channelPoints: "Example reward redeemed"
        case .automaticReward: "100 Channel Points"
        case .bits: "125 Bits"
        case .subscription: "New subscriber"
        case .resubscription: "Subscribed for 6 months"
        case .giftSubscriptions: "5 gift subscriptions"
        case .raid: "Raid with 24 viewers"
        }
        let rule = rule(for: kind)
        var lines = [detail]
        if rule.includeViewer { lines.append("Example viewer") }
        if rule.includeViewerText && kind.includesText { lines.append("Thanks for the stream!") }
        return makeTicket(kind, rule: rule, details: lines.joined(separator: "\n"), expiresAt: .distantFuture)
    }

    private func makeTicket(
        _ kind: TwitchEventKind, rule: TwitchRule, details: String, expiresAt: Date,
        redemptionKey: String? = nil, viewerKey: String? = nil
    ) -> TwitchTicket {
        let heading = Self.clean(rule.heading, limit: 42)
        return TwitchTicket(
            kind: kind, heading: heading.isEmpty ? kind.title : heading,
            body: details, footer: Self.clean(rule.footer, limit: 64),
            styleID: rule.styleID, layout: rule.layout, expiresAt: expiresAt,
            redemptionKey: redemptionKey, viewerKey: viewerKey
        )
    }

    private func pauseForLedgerIssue() {
        stop()
        ledgerIssue = "Live tickets paused because HowlSpool couldn’t verify the local event history. Restore a backup and reopen the app. Sample prints still work."
        intakeIssue = ledgerIssue
    }

    private func persistLedger() -> Bool {
        guard let preferences else { return true }
        // Avoid replacing unexpected history. Reading back only verifies the in-process defaults value.
        let current = preferences.object(forKey: Self.deliveryKey)
        guard current == nil || current is Data,
              (current as? Data) == savedLedger,
              let data = try? JSONEncoder().encode(ledger) else {
            pauseForLedgerIssue()
            return false
        }
        preferences.set(data, forKey: Self.deliveryKey)
        guard preferences.data(forKey: Self.deliveryKey) == data else {
            pauseForLedgerIssue()
            return false
        }
        savedLedger = data
        return true
    }

    private static func describe(_ kind: TwitchEventKind, event: TwitchEventPayload, rule: TwitchRule) -> String? {
        let threshold = kind.usesMinimum ? max(1, rule.minimum) : 1
        let detail: String
        switch kind {
        case .channelPoints:
            guard event.status == "unfulfilled" || event.status == "fulfilled" else { return nil }
            let reward = clean(event.reward?.title, limit: 40)
            detail = reward.isEmpty ? "Channel Points redeemed" : reward
        case .automaticReward:
            let types = [
                "single_message_bypass_sub_mode", "send_highlighted_message",
                "random_sub_emote_unlock", "chosen_sub_emote_unlock", "chosen_modified_sub_emote_unlock"
            ]
            guard let type = event.reward?.type, types.contains(type),
                  let points = event.reward?.channelPoints, points >= threshold else { return nil }
            detail = "\(points) Channel Points"
        case .bits:
            guard event.type == "cheer", let bits = event.bits, bits >= threshold else { return nil }
            detail = "\(bits) Bits"
        case .subscription:
            guard event.isGift == false else { return nil }
            detail = "New subscriber"
        case .resubscription:
            guard let months = event.cumulativeMonths, months > 0 else { return nil }
            detail = months == 1 ? "Subscribed for 1 month" : "Subscribed for \(months) months"
        case .giftSubscriptions:
            guard let total = event.total, total >= threshold else { return nil }
            detail = total == 1 ? "1 gift subscription" : "\(total) gift subscriptions"
        case .raid:
            guard let viewers = event.viewers, viewers >= threshold else { return nil }
            detail = viewers == 1 ? "Raid with 1 viewer" : "Raid with \(viewers) viewers"
        }

        var lines = [detail]
        if rule.includeViewer, event.isAnonymous != true {
            let name = clean(event.fromBroadcasterName ?? event.userName, limit: 24)
            if !name.isEmpty { lines.append(name) }
        }
        if rule.includeViewerText && kind.includesText {
            let text = clean(kind == .channelPoints ? event.userInput : event.message?.text, limit: 80)
            if !text.isEmpty { lines.append(text) }
        }
        return lines.joined(separator: "\n")
    }

    private static func identifier(_ value: String?) -> String? {
        guard let value, !value.isEmpty, value.utf8.count <= 128,
              value.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) ||
                  (97...122).contains($0) || $0 == 45 || $0 == 95 }) else { return nil }
        return value
    }

    private static func clean(_ value: String?, limit: Int) -> String {
        guard let value else { return "" }
        let normalized = String(value.unicodeScalars.prefix(512)).precomposedStringWithCanonicalMapping
        var text = ""
        for scalar in normalized.unicodeScalars {
            if scalar.properties.isWhitespace {
                text.append(" ")
            } else if scalar.properties.generalCategory != .control && scalar.properties.generalCategory != .format {
                text.unicodeScalars.append(scalar)
            }
        }
        return String(text.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(limit))
    }
}
