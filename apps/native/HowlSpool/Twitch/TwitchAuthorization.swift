//
//  TwitchAuthorization.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import CryptoKit
import Foundation
import Network
import Security

enum TwitchFailure: LocalizedError {
    case invalidClient, noRules, openingBrowser, callbackUnavailable, callbackExpired, declined
    case keychain, credentials, missingScopes, invalidResponse, authorizationRevoked
    case disconnected, invalidReconnect, request(Int)

    var errorDescription: String? {
        switch self {
        case .invalidClient: "Enter the Client ID of your public Twitch app."
        case .noRules: "Enable at least one Twitch rule."
        case .openingBrowser: "HowlSpool couldn’t open the Twitch sign-in page."
        case .callbackUnavailable: "Couldn’t bind the local Twitch sign-in port (42813)."
        case .callbackExpired: "Twitch sign-in expired. Start again when ready."
        case .declined: "Twitch sign-in was declined. You can try again."
        case .keychain: "HowlSpool couldn’t access Twitch credentials in your Mac Keychain."
        case .credentials: "Twitch credentials expired or changed. Start again to sign in."
        case .missingScopes: "Twitch didn’t grant all permissions for the enabled rules."
        case .invalidResponse: "Twitch returned a response HowlSpool couldn’t use."
        case .authorizationRevoked: "Twitch revoked a subscription. Review access and start again."
        case .disconnected: "Twitch connection timed out or dropped."
        case .invalidReconnect: "Twitch supplied an unexpected reconnect address."
        case .request(401): "Twitch rejected the current authorization. Start again to sign in."
        case .request(403): "Twitch denied an event subscription. Check your channel and permissions."
        case .request(409): "Twitch reports this subscription is already active. Stop another listener and try again."
        case .request(429): "Twitch rate limited the request. Wait a moment before starting again."
        case .request(let status): "Twitch returned HTTP \(status)."
        }
    }
}

private final class TwitchNoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}

enum TwitchHTTP {
    static func eventSession() -> URLSession {
        URLSession(configuration: .ephemeral, delegate: TwitchNoRedirects(), delegateQueue: nil)
    }

    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 10
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        return URLSession(configuration: config, delegate: TwitchNoRedirects(), delegateQueue: nil)
    }()

    static func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw TwitchFailure.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw TwitchFailure.request(http.statusCode) }
        guard data.count <= 65_536 else { throw TwitchFailure.invalidResponse }
        return data
    }
}

struct TwitchCredentials: Codable {
    let clientID: String
    let userID: String
    let accessToken: String
    let refreshToken: String
}

enum TwitchAuthorization {
    static let redirectURI = "http://localhost:42813/callback"
    private static let idHost = URL(string: "https://id.twitch.tv")!

    struct Token: Decodable {
        let accessToken: String
        let refreshToken: String
        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case refreshToken = "refresh_token"
        }
    }

    struct Identity: Decodable {
        let clientID: String
        let userID: String
        let scopes: [String]?
        let expiresIn: Int
        enum CodingKeys: String, CodingKey {
            case clientID = "client_id"
            case userID = "user_id"
            case expiresIn = "expires_in"
            case scopes
        }
    }

    static func validClientID(_ id: String) -> Bool {
        (1...80).contains(id.utf8.count) && id.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
        }
    }

    @MainActor
    static func signIn(clientID: String, scopes: Set<String>) async throws -> Token {
        let state = try randomString()
        let verifier = try randomString()
        let challenge = base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        var authorize = URLComponents(url: idHost.appending(path: "oauth2/authorize"), resolvingAgainstBaseURL: false)!
        authorize.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: redirectURI),
            .init(name: "response_type", value: "code"),
            .init(name: "state", value: state),
            .init(name: "scope", value: scopes.sorted().joined(separator: " ")),
            .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "S256"),
        ]
        guard let url = authorize.url else { throw TwitchFailure.invalidClient }
        let code = try await TwitchLoopback().waitForCode(state: state, opening: url)
        return try await tokenRequest([
            "client_id": clientID, "grant_type": "authorization_code", "code": code,
            "redirect_uri": redirectURI, "code_verifier": verifier,
        ])
    }

    static func refresh(_ credential: TwitchCredentials) async throws -> Token {
        try await tokenRequest([
            "client_id": credential.clientID, "grant_type": "refresh_token", "refresh_token": credential.refreshToken,
        ])
    }

    static func validate(_ token: String, clientID: String) async throws -> Identity {
        var request = URLRequest(url: idHost.appending(path: "oauth2/validate"))
        request.setValue("OAuth \(token)", forHTTPHeaderField: "Authorization")
        let identity = try JSONDecoder().decode(Identity.self, from: await TwitchHTTP.send(request))
        guard identity.clientID == clientID, !identity.userID.isEmpty, identity.expiresIn > 0 else {
            throw TwitchFailure.credentials
        }
        return identity
    }

    private static func tokenRequest(_ parameters: [String: String]) async throws -> Token {
        var request = URLRequest(url: idHost.appending(path: "oauth2/token"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formBody(parameters)
        let response = try JSONDecoder().decode(Token.self, from: await TwitchHTTP.send(request))
        guard !response.accessToken.isEmpty, !response.refreshToken.isEmpty else { throw TwitchFailure.credentials }
        return response
    }

    static func formBody(_ values: [String: String]) -> Data {
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        func encode(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: safe) ?? "" }
        return Data(values.sorted { $0.key < $1.key }.map { "\(encode($0.key))=\(encode($0.value))" }
            .joined(separator: "&").utf8)
    }

    private static func randomString() throws -> String {
        var bytes = Data(count: 32)
        let result = bytes.withUnsafeMutableBytes { buffer in
            guard let base = buffer.baseAddress else { return errSecAllocate }
            return SecRandomCopyBytes(kSecRandomDefault, buffer.count, base)
        }
        guard result == errSecSuccess else { throw TwitchFailure.credentials }
        return base64URL(bytes)
    }

    private static func base64URL(_ bytes: Data) -> String {
        bytes.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

enum TwitchKeychain {
    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "com.mrdemonwolf.howlspool") + ".twitch",
            kSecAttrAccount as String: "oauth",
        ]
    }

    static func read() throws -> TwitchCredentials? {
        var requested = query
        requested[kSecReturnData as String] = true
        requested[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        let result = SecItemCopyMatching(requested as CFDictionary, &value)
        if result == errSecItemNotFound { return nil }
        guard result == errSecSuccess, let data = value as? Data,
              let secret = try? JSONDecoder().decode(TwitchCredentials.self, from: data) else { throw TwitchFailure.keychain }
        return secret
    }

    static func save(_ credential: TwitchCredentials) throws {
        let data = try JSONEncoder().encode(credential)
        let value = [kSecValueData as String: data]
        var status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw TwitchFailure.keychain }
    }

    static func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw TwitchFailure.keychain }
    }
}

@MainActor
private final class TwitchLoopback {
    private var listener: NWListener?
    private var continuation: CheckedContinuation<String, Error>?
    private var deadline: Task<Void, Never>?
    private var peers: [UUID: NWConnection] = [:]
    private var claimed = false
    private static let endpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: 42813)

    func waitForCode(state: String, opening url: URL) async throws -> String {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = Self.endpoint
        let listener: NWListener
        do { listener = try NWListener(using: parameters) }
        catch { throw TwitchFailure.callbackUnavailable }
        self.listener = listener
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                guard !Task.isCancelled else {
                    finish(.failure(CancellationError()))
                    return
                }
                deadline = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(120)) } catch { return }
                    self?.finish(.failure(TwitchFailure.callbackExpired))
                }
                listener.stateUpdateHandler = { [weak self] status in
                    Task { @MainActor in
                        guard let self, self.continuation != nil else { return }
                        if status == .ready, !NSWorkspace.shared.open(url) {
                            self.finish(.failure(TwitchFailure.openingBrowser))
                        } else {
                            switch status {
                            case .failed, .waiting: self.finish(.failure(TwitchFailure.callbackUnavailable))
                            default: break
                            }
                        }
                    }
                }
                listener.newConnectionHandler = { [weak self] connection in
                    Task { @MainActor in
                        guard let self, self.continuation != nil, !self.claimed, self.peers.count < 4 else {
                            connection.cancel()
                            return
                        }
                        let id = UUID()
                        self.peers[id] = connection
                        connection.start(queue: .main)
                        self.read(connection, id: id, state: state, buffered: Data())
                    }
                }
                listener.start(queue: .main)
            }
        } onCancel: {
            Task { @MainActor in self.finish(.failure(CancellationError())) }
        }
    }

    private func read(_ connection: NWConnection, id: UUID, state: String, buffered: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] content, _, complete, error in
            Task { @MainActor in
                guard let self, self.peers[id] != nil else { return }
                let data = buffered + (content ?? Data())
                let terminator = Data("\r\n\r\n".utf8)
                if data.count <= 8192, let end = data.range(of: terminator), !self.claimed {
                    let request = String(data: data[..<end.lowerBound], encoding: .utf8) ?? ""
                    let result = TwitchLoopbackRequest.parse(request, state: state)
                    if let result {
                        self.claimed = true
                        self.listener?.cancel()
                        self.reply(connection, id: id, result: result)
                    } else {
                        self.reply(connection, id: id, result: nil)
                    }
                } else if complete || error != nil || data.count > 8192 || self.claimed {
                    self.peers.removeValue(forKey: id)?.cancel()
                } else {
                    self.read(connection, id: id, state: state, buffered: data)
                }
            }
        }
    }

    private func reply(_ connection: NWConnection, id: UUID, result: Result<String, Error>?) {
        let body: String = result == nil
            ? "This is not the active HowlSpool sign-in callback."
            : "Return to HowlSpool to check your Twitch sign-in."
        let status = result == nil ? "400 Bad Request" : "200 OK"
        let message = "HTTP/1.1 \(status)\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: \(body.utf8.count)\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n\(body)"
        connection.send(content: Data(message.utf8), completion: .contentProcessed { [weak self] _ in
            Task { @MainActor in
                self?.peers.removeValue(forKey: id)?.cancel()
                if let result { self?.finish(result) }
            }
        })
    }

    private func finish(_ result: Result<String, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        deadline?.cancel()
        deadline = nil
        listener?.cancel()
        listener = nil
        for peer in peers.values { peer.cancel() }
        peers.removeAll()
        continuation.resume(with: result)
    }
}

enum TwitchLoopbackRequest {
    static func parse(_ request: String, state: String) -> Result<String, Error>? {
        let lines = request.components(separatedBy: "\r\n")
        guard let first = lines.first else { return nil }
        let parts = first.split(separator: " ")
        let hosts = lines.dropFirst().filter { $0.lowercased().hasPrefix("host:") }
        guard parts.count == 3, parts[0] == "GET", parts[2] == "HTTP/1.1",
              hosts.count == 1, hosts[0].dropFirst(5).trimmingCharacters(in: .whitespaces).lowercased() == "localhost:42813",
              parts[1].hasPrefix("/callback?"),
              let url = URLComponents(string: String(parts[1])),
              url.path == "/callback", url.fragment == nil,
              let fields = url.queryItems else { return nil }
        func one(_ name: String) -> String? {
            let values = fields.filter { $0.name == name }
            return values.count == 1 ? values[0].value : nil
        }
        guard one("state") == state else { return nil }
        if one("error") != nil { return .failure(TwitchFailure.declined) }
        guard let code = one("code"), (1...256).contains(code.utf8.count),
              code.utf8.allSatisfy({ (33...126).contains($0) }) else { return nil }
        return .success(code)
    }
}
