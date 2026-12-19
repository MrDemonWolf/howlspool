//
//  TwitchRulesTests.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import HowlSpool

@MainActor
@Suite("Twitch ticket rules")
struct TwitchRulesTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let historyKey = "howlspool.twitch.delivery-ledger"

    @Test func requestsOnlyEnabledSubscriptionsAndScopes() {
        let rules = TwitchRules(preferences: nil)
        rules.setRule(TwitchRule(enabled: true, rewardID: "test-reward"), for: .channelPoints)
        rules.setRule(TwitchRule(enabled: true), for: .automaticReward)
        rules.setRule(TwitchRule(enabled: true), for: .raid)

        #expect(rules.requiredScopes == ["channel:read:redemptions"])
        let subscriptions = rules.subscriptions(broadcasterID: "42")
        #expect(subscriptions.count == 4)
        #expect(subscriptions.first { $0.type.hasSuffix(".update") }?.condition ==
                ["broadcaster_user_id": "42", "reward_id": "test-reward"])
        #expect(subscriptions.first { $0.type == TwitchEventKind.automaticReward.rawValue }?.version == "2")
        #expect(subscriptions.first { $0.type == TwitchEventKind.raid.rawValue }?.condition ==
                ["to_broadcaster_user_id": "42"])
    }

    @Test func stripsUntrustedFormattingAndKeepsSamplesSeparate() throws {
        let rules = TwitchRules(preferences: nil)
        rules.setRule(TwitchRule(
            enabled: true, includeViewer: true, includeViewerText: true, heading: "Cheers", layout: .headline
        ), for: .bits)
        rules.arm(broadcasterID: "42")
        let sample = rules.sample(.bits)
        #expect(sample.layout == .headline)
        #expect(sample.body.contains("Example viewer\nThanks for the stream!"))
        #expect(rules.claim(sample.id, now: now) == nil)
        #expect(rules.pending.isEmpty)

        let event = TwitchEventPayload(
            type: "cheer", userID: "7", userName: "Test\u{202E}Name", broadcasterID: "42",
            message: TwitchEventPayload.Message(text: "Thanks\n\n\t\u{001B} everyone "), bits: 125
        )
        rules.ingest(notice(.bits, "bits-1", event), now: now)
        let ticket = try #require(rules.pending.first)
        #expect(ticket.heading == "Cheers")
        #expect(ticket.body == "125 Bits\nTestName\nThanks everyone")
        #expect(rules.claim(ticket.id, now: now) == ticket)
        #expect(rules.claim(ticket.id, now: now) == nil)
    }

    @Test(arguments: TwitchEventKind.allCases)
    func sampleFitsEachTicketLayout(_ kind: TwitchEventKind) throws {
        let rules = TwitchRules(preferences: nil)
        let sample = rules.sample(kind)
        let rasters = try StreamTicketLayout.Style.allCases.map { style in
            try StreamTicketLayout.render(heading: sample.heading, body: sample.body, layout: style)
        }
        #expect(rasters.allSatisfy { $0.width == 384 && $0.height <= StreamTicketLayout.maximumRows })
        #expect(Set(rasters.map(\.rows)).count == StreamTicketLayout.Style.allCases.count)
    }

    @Test func canceledRewardsRemovePendingAndRejectOutOfOrderAdds() {
        let rules = TwitchRules(preferences: nil)
        rules.setRule(TwitchRule(enabled: true, rewardID: "selected"), for: .channelPoints)
        rules.arm()
        var event = TwitchEventPayload(id: "redemption-1", status: "unfulfilled", userID: "7",
                                      reward: TwitchEventPayload.Reward(id: "selected", title: "Print"))
        let time = now
        rules.ingest(notice(.channelPoints, "reward-1", event), now: time)
        #expect(rules.pending.count == 1)

        event.status = "canceled"
        rules.ingest(update("update-1", event, time), now: time)
        #expect(rules.pending.isEmpty)
        event.id = "redemption-2"
        rules.ingest(update("update-2", event, time), now: time)
        event.status = "unfulfilled"
        rules.ingest(notice(.channelPoints, "reward-2", event), now: time)
        #expect(rules.pending.isEmpty)
    }

    @Test func automaticRewardV2DecodesCurrentPointsAndMessageFields() throws {
        let rules = TwitchRules(preferences: nil)
        rules.setRule(TwitchRule(enabled: true, minimum: 100, includeViewerText: true), for: .automaticReward)
        rules.arm(broadcasterID: "42")
        let payload = Data(#"""
        {
          "id":"redemption-42", "broadcaster_user_id":"42", "user_id":"7",
          "reward":{"type":"send_highlighted_message","channel_points":100},
          "message":{"text":"Hello from chat","fragments":[]}
        }
        """#.utf8)
        let event = try JSONDecoder().decode(TwitchEventPayload.self, from: payload)
        rules.ingest(notice(.automaticReward, "points-1", event), now: now)
        #expect(rules.pending.first?.body == "100 Channel Points\nHello from chat")
    }

    @Test func giftBatchMakesOneAnonymousTicketAndRecipientEventsDoNot() throws {
        let rules = TwitchRules(preferences: nil)
        rules.setRule(TwitchRule(enabled: true), for: .subscription)
        rules.setRule(TwitchRule(enabled: true, includeViewer: true), for: .giftSubscriptions)
        rules.arm()
        for index in 1...50 {
            let event = TwitchEventPayload(userID: String(index), isGift: true)
            rules.ingest(notice(.subscription, "recipient-\(index)", event), now: now)
        }
        #expect(rules.pending.isEmpty)

        let gift = notice(.giftSubscriptions, "gift-batch", TwitchEventPayload(
            userID: "70", userName: "Hidden", total: 50, isAnonymous: true
        ))
        rules.ingest(gift, now: now)
        rules.ingest(gift, now: now)
        let ticket = try #require(rules.pending.first)
        #expect(rules.pending.count == 1)
        #expect(ticket.body == "50 gift subscriptions")
    }

    @Test func persistedIDsPreventDuplicatesWithoutRestoringTheQueue() throws {
        let key = "HowlSpool-TwitchRules-\(UUID())"
        let preferences = try #require(UserDefaults(suiteName: key))
        defer { preferences.removePersistentDomain(forName: key) }
        let first = TwitchRules(preferences: preferences)
        first.setRule(TwitchRule(enabled: true), for: .raid)
        first.arm()
        let incoming = notice(.raid, "raid-1", TwitchEventPayload(fromBroadcasterID: "14", viewers: 20))
        first.ingest(incoming, now: now)
        #expect(first.pending.count == 1)

        let reopened = TwitchRules(preferences: preferences)
        #expect(!reopened.isArmed)
        #expect(reopened.pending.isEmpty)
        #expect(reopened.rule(for: .raid).enabled)
        reopened.arm()
        reopened.ingest(incoming, now: now.addingTimeInterval(40))
        #expect(reopened.pending.isEmpty)
    }

    @Test func unreadableHistoryBlocksLiveTicketsButKeepsSamplesAvailable() throws {
        let key = "HowlSpool-TwitchRules-\(UUID())"
        let preferences = try #require(UserDefaults(suiteName: key))
        defer { preferences.removePersistentDomain(forName: key) }
        let damaged = Data("incomplete history".utf8)
        preferences.set(damaged, forKey: historyKey)

        let rules = TwitchRules(preferences: preferences)
        rules.setRule(TwitchRule(enabled: true), for: .raid)
        rules.arm()
        rules.ingest(notice(.raid, "raid-1", .init(fromBroadcasterID: "14", viewers: 20)), now: now)
        #expect(!rules.isArmed)
        #expect(rules.ledgerIssue != nil)
        #expect(rules.pending.isEmpty)
        #expect(!rules.sample(.raid).body.isEmpty)
        #expect(preferences.data(forKey: historyKey) == damaged)
    }

    @Test func ignoredHistoryWritePausesBeforeQueueing() throws {
        final class ReadOnlyDefaults: UserDefaults {
            override func set(_ value: Any?, forKey defaultName: String) {}
        }

        let preferences = try #require(ReadOnlyDefaults(suiteName: "HowlSpool-TwitchRules-\(UUID())"))
        let rules = TwitchRules(preferences: preferences)
        rules.setRule(TwitchRule(enabled: true), for: .raid)
        rules.arm()
        #expect(rules.isArmed)
        rules.ingest(notice(.raid, "raid-1", .init(fromBroadcasterID: "14", viewers: 20)), now: now)
        #expect(!rules.isArmed)
        #expect(rules.ledgerIssue != nil)
        #expect(rules.pending.isEmpty)
    }

    @Test func changedHistoryDuringReviewBlocksDispatchUntilRestored() throws {
        let key = "HowlSpool-TwitchRules-\(UUID())"
        let preferences = try #require(UserDefaults(suiteName: key))
        defer { preferences.removePersistentDomain(forName: key) }
        let rules = TwitchRules(preferences: preferences)
        rules.setRule(TwitchRule(enabled: true), for: .raid)
        rules.arm()
        let event = TwitchEventPayload(fromBroadcasterID: "14", viewers: 20)
        let incoming = notice(.raid, "raid-1", event)
        rules.ingest(incoming, now: now)
        let ticket = try #require(rules.pending.first)
        let backup = try #require(preferences.data(forKey: historyKey))

        preferences.set("unexpected value", forKey: historyKey)
        #expect(rules.claim(ticket.id, now: now) == nil)
        #expect(rules.ledgerIssue != nil)
        #expect(rules.pending.isEmpty)
        rules.arm()
        #expect(!rules.isArmed)
        #expect(preferences.string(forKey: historyKey) == "unexpected value")

        preferences.set(backup, forKey: historyKey)
        let restored = TwitchRules(preferences: preferences)
        restored.arm()
        #expect(restored.ledgerIssue == nil)
        restored.ingest(incoming, now: now)
        #expect(restored.pending.isEmpty)
        restored.ingest(notice(.raid, "raid-2", event), now: now)
        let fresh = try #require(restored.pending.first)
        #expect(restored.claim(fresh.id, now: now) == fresh)
    }

    @Test func limitsApprovalRateQueueAndExpiry() {
        let rules = TwitchRules(preferences: nil)
        for kind in TwitchEventKind.allCases {
            rules.setRule(TwitchRule(enabled: true), for: kind)
        }
        rules.arm(broadcasterID: "42")
        rules.ingest(notice(.bits, "bits", .init(type: "cheer", userID: "1", broadcasterID: "42", bits: 100)), now: now)
        rules.ingest(notice(.subscription, "sub", .init(userID: "2", broadcasterID: "42", isGift: false)), now: now)
        rules.ingest(notice(.resubscription, "resub", .init(userID: "3", broadcasterID: "42", cumulativeMonths: 2)), now: now)
        rules.ingest(notice(.giftSubscriptions, "gift", .init(userID: "4", broadcasterID: "42", total: 2)), now: now)
        rules.ingest(notice(.raid, "raid", .init(toBroadcasterID: "42", fromBroadcasterID: "5", viewers: 20)), now: now)
        rules.ingest(notice(.channelPoints, "reward", .init(id: "reward-1", status: "unfulfilled", userID: "6",
                                                           broadcasterID: "42")), now: now)
        #expect(rules.pending.count == 5)

        let ids = rules.pending.map(\.id)
        for id in ids.prefix(3) { #expect(rules.claim(id, now: now) != nil) }
        #expect(ids.dropFirst(3).allSatisfy { rules.claim($0, now: now) == nil })
        #expect(rules.pending.count == 2)
        if let last = ids.last { #expect(rules.claim(last, now: now.addingTimeInterval(121)) == nil) }
        #expect(rules.pending.isEmpty)
    }

    @Test func rejectsWrongBroadcasterAndTimestamps() {
        let rules = TwitchRules(preferences: nil)
        rules.setRule(TwitchRule(enabled: true), for: .raid)
        rules.arm(broadcasterID: "42")
        let event = TwitchEventPayload(toBroadcasterID: "42", fromBroadcasterID: "7", viewers: 10)
        let incoming = notice(.raid, "raid-stale", event)
        rules.ingest(incoming, now: now.addingTimeInterval(601))
        rules.ingest(incoming, now: now.addingTimeInterval(-31))
        var wrong = event
        wrong.toBroadcasterID = "43"
        rules.ingest(notice(.raid, "raid-wrong", wrong), now: now)
        #expect(rules.pending.isEmpty)
        rules.ingest(incoming, now: now)
        #expect(rules.pending.count == 1)
        rules.stop()
        #expect(rules.pending.isEmpty)
    }

    @Test func checksViewerCooldownAgainWhenApproving() throws {
        let rules = TwitchRules(preferences: nil)
        rules.setRule(TwitchRule(enabled: true), for: .subscription)
        rules.setRule(TwitchRule(enabled: true), for: .bits)
        rules.arm()
        rules.ingest(notice(.bits, "bits", .init(type: "cheer", userID: "7", bits: 100)), now: now)
        let later = now.addingTimeInterval(61)
        rules.ingest(notice(.subscription, "sub", .init(userID: "7", isGift: false)), now: later)
        let bits = try #require(rules.pending.first { $0.kind == .bits })
        let sub = try #require(rules.pending.first { $0.kind == .subscription })
        #expect(rules.claim(bits.id, now: later) == bits)
        #expect(rules.claim(sub.id, now: later) == nil)
        #expect(rules.claim(sub.id, now: later.addingTimeInterval(60)) == sub)
    }

    @Test func hourlyAllowanceSurvivesDisarmAndRearm() {
        let rules = TwitchRules(preferences: nil)
        let examples: [(TwitchEventKind, TwitchEventPayload)] = [
            (.bits, TwitchEventPayload(type: "cheer", userID: "1", bits: 100)),
            (.subscription, TwitchEventPayload(userID: "2", isGift: false)),
            (.raid, TwitchEventPayload(fromBroadcasterID: "3", viewers: 10)),
        ]
        for (kind, _) in examples { rules.setRule(TwitchRule(enabled: true), for: kind) }

        for batch in 0..<6 {
            let time = now.addingTimeInterval(Double(batch * 61))
            rules.arm()
            for (index, example) in examples.enumerated() {
                rules.ingest(notice(example.0, "hour-\(batch)-\(index)", example.1), now: time)
            }
            #expect(rules.pending.count == 3)
            for id in rules.pending.map(\.id) {
                #expect((rules.claim(id, now: time) != nil) == (batch < 5))
            }
            rules.stop()
        }
    }

    private func notice(_ kind: TwitchEventKind, _ id: String, _ event: TwitchEventPayload) -> TwitchNotification {
        TwitchNotification(messageID: id, sentAt: now, type: kind.rawValue,
                           version: kind == .automaticReward ? "2" : "1", event: event)
    }

    private func update(_ id: String, _ event: TwitchEventPayload, _ date: Date) -> TwitchNotification {
        TwitchNotification(messageID: id, sentAt: date,
                           type: "channel.channel_points_custom_reward_redemption.update", version: "1", event: event)
    }
}
