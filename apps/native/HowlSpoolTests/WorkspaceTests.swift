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
    @Test func actionButtonsKeepTheSameSizeAcrossStates() {
        func size(_ title: String, among alternatives: [String], icon: String) -> NSSize {
            let button = Button {} label: {
                SetupActionLabel(title: title, alternatives: alternatives, systemImage: icon)
            }
            .buttonStyle(.borderedProminent)
            return NSHostingView(rootView: button).fittingSize
        }

        let printer = ["Scan for Printers", "Stop Scan"]
        let twitch = ["Connect with Twitch", "Cancel Sign-in", "Start Listening", "Stop Listening", "Get a New Code"]
        let scan = size(printer[0], among: printer, icon: "dot.radiowaves.left.and.right")
        let connect = size(twitch[0], among: twitch, icon: "bolt.horizontal")
        #expect(scan.width > 0 && connect.width > 0)
        #expect(scan == size(printer[1], among: printer, icon: "stop.fill"))
        for title in twitch.dropFirst() {
            #expect(connect == size(title, among: twitch, icon: "stop.fill"))
        }
        let copy = ["Copy Code", "Copied"]
        #expect(size(copy[0], among: copy, icon: "doc.on.doc") == size(copy[1], among: copy, icon: "checkmark"))
        let save = ["Save Template", "Save Changes"]
        #expect(size(save[0], among: save, icon: "square.and.arrow.down") ==
                size(save[1], among: save, icon: "square.and.arrow.down"))
    }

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
        var initialColumnWidth: CGFloat?
        for width in [1130, 760, 1130] {
            window.setContentSize(NSSize(width: width, height: 500))
            window.layoutIfNeeded()
            host.layoutSubtreeIfNeeded()
            let split = try #require(firstView(NSSplitView.self, in: host))
            let sidebar = try #require(split.arrangedSubviews.first)
            // AppKit can add space around the SwiftUI list inside the split column.
            let list = try #require(firstView(NSScrollView.self, in: sidebar))
            #expect(abs(list.frame.width - WorkspaceSidebar.width) < 1,
                    "List \(list.frame.width), column \(sidebar.frame.width) at window width \(width)")
            if let initialColumnWidth {
                #expect(abs(sidebar.frame.width - initialColumnWidth) < 1)
            } else {
                initialColumnWidth = sidebar.frame.width
            }
        }
    }

    private func firstView<V: NSView>(_ type: V.Type, in view: NSView) -> V? {
        if let match = view as? V { return match }
        for child in view.subviews {
            if let match = firstView(type, in: child) { return match }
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
