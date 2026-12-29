//
//  HowlSpoolApp.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Sparkle
import SwiftUI

@main
struct HowlSpoolApp: App {
    @State private var printer = PrinterController()
    @State private var library = TemplateLibrary()
    @State private var assets = AssetLibrary()
    @State private var twitch = TwitchConnection()
    @State private var rules = TwitchRules()

    private let updates = AppUpdates()
    @AppStorage("nightlyUpdates") private var nightly = false

    var body: some Scene {
        Window("HowlSpool", id: "editor") {
            WorkspaceView(printer: printer, library: library, assets: assets, twitch: twitch, rules: rules)
                .frame(minWidth: 760, minHeight: 500)
        }
        .defaultSize(width: 1130, height: 730)
        .commands {
            SidebarCommands()
            CommandGroup(after: .appInfo) {
                if let controller = updates.controller {
                    Button("Check for Updates…") { controller.checkForUpdates(nil) }
                    Toggle("Use Nightly Builds", isOn: $nightly)
                        .onChange(of: nightly) { _, _ in controller.updater.resetUpdateCycle() }
                }
            }
        }
    }
}

@MainActor
private final class AppUpdates: NSObject, SPUUpdaterDelegate {
    private(set) var controller: SPUStandardUpdaterController?

    override init() {
        super.init()
        guard let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
              Data(base64Encoded: key)?.count == 32 else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    }

    func feedURLString(for updater: SPUUpdater) -> String? {
        UserDefaults.standard.bool(forKey: "nightlyUpdates")
            ? "https://github.com/MrDemonWolf/howlspool/releases/download/nightly/appcast-nightly.xml"
            : nil
    }
}
