//
//  TwitchTransportTests.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import HowlSpool

@Suite("Twitch transport")
struct TwitchTransportTests {
    @Test func callbackMatchesActiveStateAndLoopbackAddress() throws {
        let base = "GET /callback?state=expected&code=example HTTP/1.1\r\nHost: localhost:42813"
        #expect(try TwitchLoopbackRequest.parse(base, state: "expected")?.get() == "example")
        #expect(TwitchLoopbackRequest.parse(base, state: "another") == nil)
        #expect(TwitchLoopbackRequest.parse(base.replacingOccurrences(of: "/callback", with: "/"), state: "expected") == nil)
        #expect(TwitchLoopbackRequest.parse(base.replacingOccurrences(of: "localhost", with: "example.invalid"), state: "expected") == nil)
        #expect(TwitchLoopbackRequest.parse(base.replacingOccurrences(of: "code=example", with: "code=one&code=two"), state: "expected") == nil)
        let denied = base.replacingOccurrences(of: "code=example", with: "error=access_denied")
        #expect(throws: TwitchFailure.self) {
            try #require(TwitchLoopbackRequest.parse(denied, state: "expected")).get()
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
