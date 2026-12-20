//
//  TwitchConnection.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Observation

@MainActor
@Observable
final class TwitchConnection {
    static let bundledClientID: String? = {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "TwitchClientID") as? String,
              TwitchAuthorization.validClientID(id) else { return nil }
        return id
    }()

    private(set) var signInCode: TwitchAuthorization.DeviceCode?
    private(set) var signInCodeExpiresAt: Date?
    private(set) var signInCodeExpired = false
    private(set) var isSigningIn = false
    private(set) var hasSavedSignIn = false

    var clientID = UserDefaults.standard.string(forKey: "howlspool.twitch.client-id") ?? "" {
        didSet {
            UserDefaults.standard.set(clientID, forKey: "howlspool.twitch.client-id")
            if clientID != oldValue { hasSavedSignIn = false }
        }
    }
    var canSignIn: Bool { TwitchAuthorization.validClientID(effectiveClientID) }
    private var effectiveClientID: String {
        Self.bundledClientID ?? clientID.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private(set) var status = "Twitch is stopped."
    private(set) var isListening = false
    private(set) var isBusy = false
    private(set) var broadcasterID: String?

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var runID: UUID?
    @ObservationIgnored private var sockets: [URLSessionWebSocketTask] = []
    @ObservationIgnored private let session = TwitchHTTP.eventSession()

    func restoreSavedSignIn() {
        guard task == nil, canSignIn else { return }
        hasSavedSignIn = (try? TwitchKeychain.read())?.clientID == effectiveClientID
    }

    func signIn() {
        connect(scopes: TwitchEventKind.signInScopes, interactive: true) { [weak self] _ in
            self?.reset(status: "Signed in to Twitch.")
        }
    }

    func start(scopes: Set<String>, subscriptions: @escaping (String) -> [TwitchSubscription],
               onEvent: @escaping (TwitchNotification) -> Void) {
        guard task == nil else { return }
        guard hasSavedSignIn else {
            status = "Connect with Twitch before starting the listener."
            return
        }
        guard !subscriptions("0").isEmpty else {
            status = TwitchFailure.noRules.localizedDescription
            return
        }
        connect(scopes: scopes, interactive: false) { [weak self] access in
            guard let self else { return }
            var access = access
            let requested = subscriptions(access.credentials.userID)
            guard !requested.isEmpty else { throw TwitchFailure.noRules }
            broadcasterID = access.credentials.userID
            try await listen(access: &access, scopes: scopes, requested: requested, onEvent: onEvent)
        }
    }

    private func connect(scopes: Set<String>, interactive: Bool, run: @escaping (Access) async throws -> Void) {
        guard task == nil else { return }
        guard canSignIn else {
            status = TwitchFailure.invalidClient.localizedDescription
            return
        }
        let id = effectiveClientID
        let sessionID = UUID()
        runID = sessionID
        status = "Checking Twitch sign-in…"
        signInCodeExpired = false
        isSigningIn = interactive
        isBusy = true
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let access = try await authorize(clientID: id, scopes: scopes, interactive: interactive)
                try Task.checkCancellation()
                hasSavedSignIn = true
                try await run(access)
            } catch {
                guard runID == sessionID, !Task.isCancelled else { return }
                if case TwitchFailure.credentials = error { hasSavedSignIn = false }
                if case TwitchFailure.missingScopes = error { hasSavedSignIn = false }
                if case TwitchFailure.deviceExpired = error { signInCodeExpired = true }
                let description = (error as? TwitchFailure)?.localizedDescription
                    ?? "Couldn’t reach Twitch. Check your connection and try again."
                reset(status: description)
            }
        }
    }

    func stop() { reset(status: isSigningIn ? "Twitch sign-in canceled." : "Twitch is stopped.") }

    func unlink() {
        stop()
        do {
            try TwitchKeychain.delete()
            hasSavedSignIn = false
            status = "Twitch credentials removed from this Mac."
        } catch {
            status = TwitchFailure.keychain.localizedDescription
        }
    }

    private func reset(status: String) {
        task?.cancel()
        task = nil
        runID = nil
        signInCode = nil
        signInCodeExpiresAt = nil
        isSigningIn = false
        for socket in sockets { socket.cancel(with: .goingAway, reason: nil) }
        sockets.removeAll()
        broadcasterID = nil
        isListening = false
        isBusy = false
        self.status = status
    }

    /// The old and replacement sockets share authorization during an EventSub handoff.
    func handleRevocation(_ envelope: TwitchEnvelope, deleteCredentials: () throws -> Void = TwitchKeychain.delete) -> Bool {
        guard envelope.metadata.messageType == "revocation" else { return false }
        do {
            if envelope.payload.subscription?.status == "authorization_revoked" {
                hasSavedSignIn = false
                try deleteCredentials()
            }
            reset(status: TwitchFailure.authorizationRevoked.localizedDescription)
        } catch {
            reset(status: TwitchFailure.keychain.localizedDescription)
        }
        return true
    }

    private struct Access {
        let credentials: TwitchCredentials
        let checkAt: Date

        init(credentials: TwitchCredentials, expiresIn: Int) {
            self.credentials = credentials
            checkAt = Date.now.addingTimeInterval(Double(max(1, min(3300, expiresIn - 60))))
        }
    }

    private func authorize(clientID: String, scopes: Set<String>, interactive: Bool) async throws -> Access {
        if let stored = try TwitchKeychain.read(), stored.clientID == clientID {
            do {
                return try await validated(stored, scopes: scopes)
            } catch TwitchFailure.missingScopes {
                try Task.checkCancellation()
                guard interactive else { throw TwitchFailure.missingScopes }
            } catch TwitchFailure.credentials {
                try Task.checkCancellation()
                try TwitchKeychain.delete()
            }
        }
        guard interactive else { throw TwitchFailure.credentials }
        status = "Getting your Twitch code…"
        let code = try await TwitchAuthorization.requestCode(clientID: clientID, scopes: scopes)
        try Task.checkCancellation()
        signInCode = code
        signInCodeExpiresAt = .now.addingTimeInterval(Double(code.expires_in))
        status = "Waiting for you to approve on Twitch…"
        let token = try await TwitchAuthorization.poll(code, clientID: clientID, scopes: scopes)
        try Task.checkCancellation()
        signInCode = nil
        signInCodeExpiresAt = nil
        let identity = try await TwitchAuthorization.validate(token.accessToken, clientID: clientID)
        guard scopes.isSubset(of: Set(identity.scopes ?? [])) else { throw TwitchFailure.missingScopes }
        try Task.checkCancellation()
        let credential = TwitchCredentials(clientID: clientID, userID: identity.userID,
                                          accessToken: token.accessToken, refreshToken: token.refreshToken)
        try TwitchKeychain.save(credential)
        return Access(credentials: credential, expiresIn: identity.expiresIn)
    }

    private func validated(_ credential: TwitchCredentials, scopes: Set<String>) async throws -> Access {
        let identity: TwitchAuthorization.Identity
        do {
            identity = try await TwitchAuthorization.validate(credential.accessToken, clientID: credential.clientID)
        } catch TwitchFailure.request(401) {
            return try await refreshed(credential, scopes: scopes)
        }
        guard identity.userID == credential.userID else { throw TwitchFailure.credentials }
        guard scopes.isSubset(of: Set(identity.scopes ?? [])) else { throw TwitchFailure.missingScopes }
        if identity.expiresIn <= 60 { return try await refreshed(credential, scopes: scopes) }
        return Access(credentials: credential, expiresIn: identity.expiresIn)
    }

    private func refreshed(_ credential: TwitchCredentials, scopes: Set<String>) async throws -> Access {
        let token: TwitchAuthorization.Token
        do {
            token = try await TwitchAuthorization.refresh(credential)
        } catch TwitchFailure.request(400) {
            throw TwitchFailure.credentials
        } catch TwitchFailure.request(401) {
            throw TwitchFailure.credentials
        }
        let identity = try await TwitchAuthorization.validate(token.accessToken, clientID: credential.clientID)
        guard identity.userID == credential.userID else { throw TwitchFailure.credentials }
        let updated = TwitchCredentials(clientID: identity.clientID, userID: identity.userID,
                                        accessToken: token.accessToken, refreshToken: token.refreshToken)
        try Task.checkCancellation()
        try TwitchKeychain.save(updated)
        guard scopes.isSubset(of: Set(identity.scopes ?? [])) else { throw TwitchFailure.missingScopes }
        return Access(credentials: updated, expiresIn: identity.expiresIn)
    }

    private func listen(access: inout Access, scopes: Set<String>, requested: [TwitchSubscription],
                        onEvent: @escaping (TwitchNotification) -> Void) async throws {
        var failures = 0
        while !Task.isCancelled {
            do {
                var socket = open(TwitchEnvelope.address)
                var welcome = try await receiveWelcome(socket, seconds: 10)
                for subscription in requested {
                    do {
                        try await register(subscription, sessionID: welcome.id, credential: access.credentials)
                    } catch TwitchFailure.request(401) {
                        access = try await refreshed(access.credentials, scopes: scopes)
                        try await register(subscription, sessionID: welcome.id, credential: access.credentials)
                    }
                }
                try Task.checkCancellation()
                isBusy = false
                isListening = true
                status = "Listening for Twitch events."
                let clock = ContinuousClock()
                var deadline = clock.now.advanced(by: welcome.keepalive)
                while !Task.isCancelled {
                    let packet = try await Self.receive(socket, deadline: deadline)
                    try Task.checkCancellation()
                    guard let envelope = TwitchEnvelope.decode(packet) else { continue }
                    if handleRevocation(envelope) { return }
                    switch envelope.metadata.messageType {
                    case "session_keepalive":
                        deadline = clock.now.advanced(by: welcome.keepalive)
                        failures = 0
                    case "notification":
                        if let event = envelope.notification(among: requested) {
                            deadline = clock.now.advanced(by: welcome.keepalive)
                            failures = 0
                            onEvent(event)
                        }
                    case "session_reconnect":
                        guard let address = envelope.payload.session?.reconnectURL,
                              let url = TwitchEnvelope.reconnectAddress(address) else { throw TwitchFailure.invalidReconnect }
                        let incoming = open(url)
                        let previous = socket
                        let currentRun = runID
                        // Keep the original session open until Twitch welcomes the replacement.
                        let drain = Task { [weak self] in
                            while !Task.isCancelled,
                                  let packet = try? await Self.receive(previous, deadline: clock.now.advanced(by: .seconds(30))) {
                                guard !Task.isCancelled, let self, isListening, runID == currentRun else { return }
                                guard let envelope = TwitchEnvelope.decode(packet) else { continue }
                                if handleRevocation(envelope) { return }
                                if let event = envelope.notification(among: requested) { onEvent(event) }
                            }
                        }
                        do {
                            welcome = try await receiveWelcome(incoming, seconds: 25)
                            try Task.checkCancellation()
                        } catch {
                            drain.cancel()
                            close(previous)
                            throw error
                        }
                        drain.cancel()
                        close(previous)
                        socket = incoming
                        deadline = clock.now.advanced(by: welcome.keepalive)
                    default:
                        break
                    }
                    try Task.checkCancellation()
                    if Date.now >= access.checkAt {
                        access = try await validated(access.credentials, scopes: scopes)
                    }
                }
            } catch TwitchFailure.disconnected {
                try Task.checkCancellation()
                guard failures < 3 else { throw TwitchFailure.disconnected }
                for socket in sockets { socket.cancel(with: .goingAway, reason: nil) }
                sockets.removeAll()
                isListening = false
                isBusy = true
                status = "Twitch connection lost. Reconnecting…"
                try await Task.sleep(for: .milliseconds([1000, 2000, 4000][failures] + Int.random(in: 0...350)))
                failures += 1
            }
        }
    }

    private func register(_ subscription: TwitchSubscription, sessionID: String,
                          credential: TwitchCredentials) async throws {
        struct Payload: Encodable {
            let type: String
            let version: String
            let condition: [String: String]
            let transport: [String: String]
        }
        let url = URL(string: "https://api.twitch.tv/helix/eventsub/subscriptions")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(credential.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(credential.clientID, forHTTPHeaderField: "Client-Id")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Payload(
            type: subscription.type, version: subscription.version, condition: subscription.condition,
            transport: ["method": "websocket", "session_id": sessionID]
        ))
        _ = try await TwitchHTTP.send(request)
    }

    private func open(_ address: URL) -> URLSessionWebSocketTask {
        let socket = session.webSocketTask(with: address)
        socket.maximumMessageSize = 65_536
        sockets.append(socket)
        socket.resume()
        return socket
    }

    private func close(_ socket: URLSessionWebSocketTask) {
        socket.cancel(with: .goingAway, reason: nil)
        sockets.removeAll { $0 === socket }
    }

    private func receiveWelcome(_ socket: URLSessionWebSocketTask, seconds: Int) async throws -> TwitchEnvelope.Welcome {
        let packet = try await Self.receive(socket, deadline: ContinuousClock.now.advanced(by: .seconds(seconds)))
        guard let welcome = TwitchEnvelope.decode(packet)?.welcome else { throw TwitchFailure.invalidResponse }
        return welcome
    }

    nonisolated private static func receive(_ socket: URLSessionWebSocketTask,
                                           deadline: ContinuousClock.Instant) async throws -> Data {
        try await withThrowingTaskGroup(of: Data.self) { group in
            group.addTask {
                do {
                    let frame = try await socket.receive()
                    guard case .string(let text) = frame, text.utf8.count <= 65_536 else {
                        throw TwitchFailure.invalidResponse
                    }
                    return Data(text.utf8)
                } catch is CancellationError {
                    throw CancellationError()
                } catch let error as TwitchFailure {
                    throw error
                } catch {
                    throw TwitchFailure.disconnected
                }
            }
            group.addTask {
                try await ContinuousClock().sleep(until: deadline)
                try Task.checkCancellation()
                socket.cancel(with: .goingAway, reason: nil)
                throw TwitchFailure.disconnected
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw TwitchFailure.disconnected }
            return first
        }
    }
}

struct TwitchEnvelope: Decodable {
    static let address = URL(string: "wss://eventsub.wss.twitch.tv/ws")!

    struct Metadata: Decodable {
        let messageID: String
        let messageType: String
        let messageTimestamp: String
        let subscriptionType: String?
        let subscriptionVersion: String?

        enum CodingKeys: String, CodingKey {
            case messageID = "message_id", messageType = "message_type", messageTimestamp = "message_timestamp"
            case subscriptionType = "subscription_type", subscriptionVersion = "subscription_version"
        }
    }

    struct Payload: Decodable {
        let session: Session?
        let event: TwitchEventPayload?
        let subscription: Subscription?
    }

    struct Session: Decodable {
        let id: String
        let keepaliveTimeoutSeconds: Int?
        let reconnectURL: String?

        enum CodingKeys: String, CodingKey {
            case id, keepaliveTimeoutSeconds = "keepalive_timeout_seconds", reconnectURL = "reconnect_url"
        }
    }

    struct Subscription: Decodable {
        let type: String
        let version: String
        let condition: [String: String]
        let status: String
    }

    struct Welcome {
        let id: String
        let keepalive: Duration
    }

    let metadata: Metadata
    let payload: Payload

    var welcome: Welcome? {
        guard metadata.messageType == "session_welcome", let session = payload.session,
              !session.id.isEmpty, let seconds = session.keepaliveTimeoutSeconds, (1...600).contains(seconds)
        else { return nil }
        return Welcome(id: session.id, keepalive: .seconds(seconds + 2))
    }

    static func decode(_ data: Data) -> Self? {
        guard data.count <= 65_536 else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    static func reconnectAddress(_ value: String) -> URL? {
        guard value.utf8.count <= 8192, let parts = URLComponents(string: value), parts.scheme == "wss",
              parts.host == address.host, parts.user == nil, parts.password == nil,
              parts.port == nil || parts.port == 443, parts.fragment == nil else { return nil }
        return URL(string: value)
    }

    func notification(among requested: [TwitchSubscription]) -> TwitchNotification? {
        guard metadata.messageType == "notification",
              let event = payload.event,
              let subscription = payload.subscription,
              subscription.status == "enabled", subscription.type == metadata.subscriptionType,
              subscription.version == metadata.subscriptionVersion,
              requested.contains(where: {
                  $0.type == subscription.type && $0.version == subscription.version && $0.condition == subscription.condition
              }),
              (1...256).contains(metadata.messageID.utf8.count),
              let sent = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(metadata.messageTimestamp))
                ?? (try? Date.ISO8601FormatStyle().parse(metadata.messageTimestamp)) else { return nil }
        return TwitchNotification(messageID: metadata.messageID, sentAt: sent,
                                  type: subscription.type, version: subscription.version, event: event)
    }
}
