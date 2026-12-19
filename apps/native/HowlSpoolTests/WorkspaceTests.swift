//
//  WorkspaceTests.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI
import Testing
@testable import HowlSpool

@MainActor
@Suite("Mac workspace")
struct WorkspaceTests {
    private func window(rules: TwitchRules) -> NSWindow {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let workspace = WorkspaceView(
            printer: PrinterController(),
            library: TemplateLibrary(file: directory.appending(path: "templates.json")),
            assets: AssetLibrary(file: directory.appending(path: "assets.json")),
            twitch: TwitchConnection(), rules: rules
        )
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1130, height: 730),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: workspace)
        return window
    }

    @Test func sidebarKeepsItsWidthWhenResizingAcrossCompactMode() throws {
        let window = window(rules: TwitchRules(preferences: nil))
        defer { window.close() }
        let host = try #require(window.contentView)
        for width in [1130, 760, 1130] {
            window.setContentSize(NSSize(width: width, height: 500))
            window.layoutIfNeeded()
            host.layoutSubtreeIfNeeded()
            let split = try #require(splitView(in: host))
            let sidebar = try #require(split.arrangedSubviews.first)
            #expect(abs(sidebar.frame.width - WorkspaceSidebar.width) < 1)
        }
    }

    private func splitView(in view: NSView) -> NSSplitView? {
        if let split = view as? NSSplitView { return split }
        for child in view.subviews {
            if let split = splitView(in: child) { return split }
        }
        return nil
    }

    @Test func expiredApprovalsClearWhileEditingANote() async throws {
        let rules = TwitchRules(preferences: nil)
        rules.setRule(TwitchRule(enabled: true), for: .bits)
        rules.arm()
        let start = Date.now.addingTimeInterval(-121)
        rules.ingest(TwitchNotification(
            messageID: "before-opening", sentAt: start, type: TwitchEventKind.bits.rawValue,
            version: "1", event: TwitchEventPayload(type: "cheer", bits: 120)
        ), now: start)
        try #require(rules.pending.count == 1)
        let window = window(rules: rules)
        defer { window.close() }
        window.layoutIfNeeded()
        let deadline = ContinuousClock.now + .seconds(2)
        while !rules.pending.isEmpty, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(rules.pending.isEmpty)
        #expect(rules.isArmed)
    }
}
