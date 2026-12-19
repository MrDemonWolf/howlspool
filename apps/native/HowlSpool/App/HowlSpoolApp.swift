//
//  HowlSpoolApp.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

@main
struct HowlSpoolApp: App {
    @State private var printer = PrinterController()
    @State private var library = TemplateLibrary()
    @State private var assets = AssetLibrary()
    @State private var twitch = TwitchConnection()
    @State private var rules = TwitchRules()

    var body: some Scene {
        Window("HowlSpool", id: "editor") {
            WorkspaceView(printer: printer, library: library, assets: assets, twitch: twitch, rules: rules)
                .frame(minWidth: 760, minHeight: 500)
        }
        .defaultSize(width: 1130, height: 730)
        .commands { SidebarCommands() }
    }
}
