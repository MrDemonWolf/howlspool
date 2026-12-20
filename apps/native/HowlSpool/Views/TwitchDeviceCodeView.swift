//
//  TwitchDeviceCodeView.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import SwiftUI

struct TwitchDeviceCodeView: View {
    let code: String
    let activationURL: URL
    let expiresAt: Date?
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Enter this code on Twitch to finish signing in.")
                .foregroundStyle(.secondary)
            HStack {
                Text(code)
                    .font(.title2.monospaced())
                    .textSelection(.enabled)
                    .accessibilityLabel("Twitch sign-in code \(code)")
                Spacer()
                Button(copied ? "Copied" : "Copy Code", systemImage: copied ? "checkmark" : "document.on.document") {
                    copied = copyCode()
                }
            }
            .padding(12)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            Link("Open twitch.tv/activate", destination: activationURL)
                .buttonStyle(.borderedProminent)
            if let expiresAt {
                TimelineView(.periodic(from: .now, by: 5)) { context in
                    if let minutes = Self.minutesUntilExpiry(expiresAt.timeIntervalSince(context.date)) {
                        Text("Expires in about \(minutes) min")
                    } else {
                        Text("This code has expired.")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    // Adapted from WolfWave’s TwitchViewModel and Pasteboard helpers, owned by MrDemonWolf, Inc.
    static func minutesUntilExpiry(_ remaining: TimeInterval) -> Int? {
        guard remaining > 0 else { return nil }
        return max(1, Int((remaining / 60).rounded(.up)))
    }

    private func copyCode() -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        guard pasteboard.setString(code, forType: .string) else { return false }
        let changeCount = pasteboard.changeCount
        Task { @MainActor in
            do { try await Task.sleep(for: .seconds(30)) }
            catch { return }
            Self.clearIfUnchanged(code, changeCount: changeCount, from: .general)
        }
        return true
    }

    // Preserve any newer clipboard entry, including a fresh copy of the same string.
    @discardableResult
    static func clearIfUnchanged(_ expectedString: String, changeCount: Int, from pasteboard: NSPasteboard) -> Bool {
        guard pasteboard.changeCount == changeCount,
              pasteboard.string(forType: .string) == expectedString else { return false }
        pasteboard.clearContents()
        return true
    }
}
