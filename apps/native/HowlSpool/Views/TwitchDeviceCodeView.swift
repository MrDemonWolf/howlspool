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
        VStack(alignment: .leading, spacing: 12) {
            Text("Enter this code on Twitch").font(.headline)
            HStack(spacing: 12) {
                Text(code)
                    .font(.title.monospaced().weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                    .textSelection(.enabled)
                    .accessibilityLabel("Twitch sign-in code \(code)")
                Button {
                    copied = copyCode()
                } label: {
                    SetupActionLabel(title: copied ? "Copied" : "Copy Code", alternatives: ["Copy Code", "Copied"],
                                     systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .help("Copy the code for 30 seconds")
                .task(id: copied) {
                    guard copied else { return }
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                    copied = false
                }
            }
            .padding(12)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            Link(destination: activationURL) {
                Label("Open twitch.tv/activate", systemImage: "arrow.up.right.square")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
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
                .frame(maxWidth: .infinity)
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
