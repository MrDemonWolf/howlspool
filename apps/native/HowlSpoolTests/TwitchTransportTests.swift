//
//  TwitchTransportTests.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import Foundation
import Testing
@testable import HowlSpool

@Suite("Twitch transport")
struct TwitchTransportTests {
    @MainActor
    @Test func expiredClipboardCleanupKeepsNewerCopies() throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        try #require(pasteboard.setString("TEST-1234", forType: .string))
        let previousCount = pasteboard.changeCount
        pasteboard.clearContents()
        try #require(pasteboard.setString("TEST-1234", forType: .string))
        #expect(!TwitchDeviceCodeView.clearIfUnchanged("TEST-1234", changeCount: previousCount, from: pasteboard))
        #expect(pasteboard.string(forType: .string) == "TEST-1234")
        #expect(TwitchDeviceCodeView.clearIfUnchanged("TEST-1234", changeCount: pasteboard.changeCount, from: pasteboard))
        #expect(pasteboard.string(forType: .string) == nil)
        #expect(TwitchDeviceCodeView.minutesUntilExpiry(61) == 2)
        #expect(TwitchDeviceCodeView.minutesUntilExpiry(1) == 1)
        #expect(TwitchDeviceCodeView.minutesUntilExpiry(0) == nil)
    }

    @MainActor
    @Test func listenerRequiresAccountAuthorizationBeforeResolvingSubscriptions() {
        let connection = TwitchConnection()
        connection.start(scopes: TwitchEventKind.signInScopes, subscriptions: { _ in
            Issue.record("Listening without a saved Twitch sign-in must stop before resolving subscriptions.")
            return []
        }, onEvent: { _ in Issue.record("No event should be delivered.") })
        #expect(!connection.isBusy && !connection.isListening)
        #expect(connection.signInCode == nil)
        #expect(TwitchEventKind.signInScopes == ["channel:read:redemptions", "bits:read", "channel:read:subscriptions"])
    }

    @Test func deviceCodeRequiresTrustedActivationURLAndTiming() throws {
        for (url, interval, expected) in [
            ("https://www.twitch.tv/activate?device-code=ABCD", 5, true),
            ("https://www.twitch.tv.example.invalid/activate", 5, false),
            ("https://www.twitch.tv/activate", 0, false),
        ] {
            let code = TwitchAuthorization.DeviceCode(device_code: "example", user_code: "ABCD",
                verification_uri: try #require(URL(string: url)), expires_in: 600, interval: interval)
            #expect(code.isValid == expected)
        }
    }

    @Test func formEncodingProtectsLiteralPlusAndAmpersand() {
        let data = TwitchAuthorization.formBody(["refresh_token": "a+b&c= d", "client_id": "publicapp"])
        #expect(String(decoding: data, as: UTF8.self) == "client_id=publicapp&refresh_token=a%2Bb%26c%3D%20d")
    }

    @Test func reconnectAcceptsOnlyTwitchSecureSocket() {
        let target = "wss://eventsub.wss.twitch.tv/ws?reconnect_token=1%2B2"
        #expect(TwitchEnvelope.reconnectAddress(target)?.absoluteString == target)
        for invalid in [
            "ws://eventsub.wss.twitch.tv/ws", "wss://example.invalid/ws",
            "wss://eventsub.wss.twitch.tv:444/ws", "wss://eventsub.wss.twitch.tv@other.invalid/",
            "wss://someone@eventsub.wss.twitch.tv/ws", "wss://eventsub.wss.twitch.tv/ws#fragment",
        ] {
            #expect(TwitchEnvelope.reconnectAddress(invalid) == nil)
        }
    }

    @MainActor
    @Test(arguments: ["authorization_revoked", "version_removed"])
    func revocationHandlerDeletesCredentialsOnlyForAuthorizationLoss(_ status: String) throws {
        let payload = #"""
        {
          "metadata": {
            "message_id": "revocation-1", "message_type": "revocation",
            "message_timestamp": "2026-12-19T20:40:00Z"
          },
          "payload": {
            "subscription": {
              "type": "channel.raid", "version": "1", "condition": {"to_broadcaster_user_id":"123"},
              "status": "\#(status)"
            }
          }
        }
        """#
        let envelope = try #require(TwitchEnvelope.decode(Data(payload.utf8)))
        let connection = TwitchConnection()
        var deleted = false
        let stopped = connection.handleRevocation(envelope) { deleted = true }
        #expect(stopped)
        #expect(deleted == (status == "authorization_revoked"))
        #expect(connection.status == TwitchFailure.authorizationRevoked.localizedDescription)
        if deleted {
            let failed = connection.handleRevocation(envelope) { throw TwitchFailure.keychain }
            #expect(failed)
            #expect(connection.status == TwitchFailure.keychain.localizedDescription)
        }
    }

    @Test func eventEnvelopeMatchesConfiguredChannel() throws {
        let payload = #"""
        {
          "metadata": {
            "message_id": "sample-1", "message_type": "notification",
            "message_timestamp": "2026-12-19T20:40:00.123456789Z",
            "subscription_type": "channel.raid", "subscription_version": "1"
          },
          "payload": {
            "subscription": {
              "type": "channel.raid", "version": "1", "condition": {"to_broadcaster_user_id":"123"},
              "status": "enabled"
            },
            "event": {"to_broadcaster_user_id":"123", "from_broadcaster_user_id":"456", "viewers":22}
          }
        }
        """#
        let envelope = try #require(TwitchEnvelope.decode(Data(payload.utf8)))
        let allowed = TwitchSubscription(type: "channel.raid", version: "1", condition: ["to_broadcaster_user_id": "123"])
        let different = TwitchSubscription(type: "channel.raid", version: "1", condition: ["to_broadcaster_user_id": "789"])
        let notification = try #require(envelope.notification(among: [allowed]))
        #expect(notification.event.viewers == 22)
        #expect(notification.messageID == "sample-1")
        #expect(envelope.notification(among: [different]) == nil)
    }
}
