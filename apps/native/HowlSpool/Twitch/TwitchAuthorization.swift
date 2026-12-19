//
//  TwitchAuthorization.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Security

enum TwitchFailure: LocalizedError {
    case invalidClient, noRules, deviceExpired, authorizationPending, slowDown, declined
    case keychain, credentials, missingScopes, invalidResponse, authorizationRevoked
    case disconnected, invalidReconnect, request(Int)

    var errorDescription: String? {
        switch self {
        case .invalidClient: "Enter the Client ID of your public Twitch app."
        case .noRules: "Enable at least one Twitch rule."
        case .deviceExpired: "The Twitch sign-in code expired. Start again."
        case .authorizationPending, .slowDown: "Waiting for Twitch approval."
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

    struct DeviceCode: Decodable {
        let device_code: String
        let user_code: String
        let verification_uri: URL
        let expires_in: Int
        let interval: Int

        var isValid: Bool {
            let url = verification_uri
            return url.scheme == "https" && ["www.twitch.tv", "twitch.tv"].contains(url.host)
                && url.user == nil && url.password == nil && url.port == nil && url.fragment == nil
                && url.path == "/activate" && !user_code.isEmpty && !device_code.isEmpty
                && (1...86_400).contains(expires_in) && (1...expires_in).contains(interval)
        }
    }

    static func requestCode(clientID: String, scopes: Set<String>) async throws -> DeviceCode {
        let data = try await post("device", ["client_id": clientID, "scopes": scopes.sorted().joined(separator: " ")])
        let code = try JSONDecoder().decode(DeviceCode.self, from: data)
        guard code.isValid else { throw TwitchFailure.invalidResponse }
        return code
    }

    static func poll(_ code: DeviceCode, clientID: String, scopes: Set<String>) async throws -> Token {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(code.expires_in)
        var interval = code.interval
        while clock.now + .seconds(interval) < deadline {
            try await clock.sleep(for: .seconds(interval))
            do {
                return try await tokenRequest([
                    "client_id": clientID, "scopes": scopes.sorted().joined(separator: " "),
                    "device_code": code.device_code, "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
                ])
            } catch TwitchFailure.authorizationPending {
                continue
            } catch TwitchFailure.slowDown {
                interval += 5
            }
        }
        try await clock.sleep(until: deadline)
        throw TwitchFailure.deviceExpired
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
        let response = try JSONDecoder().decode(Token.self, from: await post("token", parameters))
        guard !response.accessToken.isEmpty, !response.refreshToken.isEmpty else { throw TwitchFailure.credentials }
        return response
    }

    static func formBody(_ values: [String: String]) -> Data {
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        func encode(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: safe) ?? "" }
        return Data(values.sorted { $0.key < $1.key }.map { "\(encode($0.key))=\(encode($0.value))" }
            .joined(separator: "&").utf8)
    }

    private static func post(_ endpoint: String, _ parameters: [String: String]) async throws -> Data {
        var request = URLRequest(url: idHost.appending(path: "oauth2/\(endpoint)"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formBody(parameters)
        let (data, response) = try await TwitchHTTP.session.data(for: request)
        guard let http = response as? HTTPURLResponse, data.count <= 65_536 else {
            throw TwitchFailure.invalidResponse
        }
        if (200..<300).contains(http.statusCode) { return data }
        if http.statusCode == 400 {
            struct Failure: Decodable { let message: String }
            switch (try? JSONDecoder().decode(Failure.self, from: data))?.message.lowercased() {
            case "authorization_pending": throw TwitchFailure.authorizationPending
            case "slow_down": throw TwitchFailure.slowDown
            case "access_denied": throw TwitchFailure.declined
            case "invalid device code", "expired_token": throw TwitchFailure.deviceExpired
            default: break
            }
        }
        throw TwitchFailure.request(http.statusCode)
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
