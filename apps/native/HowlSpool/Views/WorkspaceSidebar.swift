//
//  WorkspaceSidebar.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

struct WorkspaceSidebar: View {
    static let width: CGFloat = 224

    enum Selection: Hashable {
        case assets
        case twitch
        case starter(LayoutTemplate.Kind)
        case saved(UUID)
    }

    @Binding var selection: Selection?
    @Binding var showPrinters: Bool
    let library: TemplateLibrary
    let editedKinds: Set<LayoutTemplate.Kind>
    let editedIDs: Set<UUID>
    let printer: PrinterController
    let pendingCount: Int

    var body: some View {
        List(selection: $selection) {
            Section(header: heading("New Print")) {
                starterRows(LayoutTemplate.Kind.basicStarters)
                DisclosureGroup {
                    starterRows(LayoutTemplate.Kind.moreStarters)
                } label: {
                    Label("More Prints", systemImage: "ellipsis.circle")
                        .badge(editedKinds.isDisjoint(with: LayoutTemplate.Kind.moreStarters) ? nil : Text("Edited"))
                }
            }
            Section(header: heading("Tools")) {
                Label("Assets", systemImage: "photo.on.rectangle")
                    .tag(Selection.assets)
                Label("Twitch Prints", systemImage: "dot.radiowaves.left.and.right")
                    .badge(pendingCount)
                    .tag(Selection.twitch)
            }
            if !library.templates.isEmpty {
                Section(header: heading("Saved Templates")) {
                    ForEach(library.templates) { template in
                        templateRow(template.kind, name: template.name, edited: editedIDs.contains(template.id))
                            .tag(Selection.saved(template.id))
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .accessibilityIdentifier("workspaceSidebar")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            printerButton.overlay(alignment: .top) { Divider() }
        }
    }

    private func starterRows(_ kinds: [LayoutTemplate.Kind]) -> some View {
        ForEach(kinds) { kind in
            templateRow(kind, edited: editedKinds.contains(kind))
                .tag(Selection.starter(kind))
                .accessibilityIdentifier("workspaceStarter.\(kind.rawValue)")
        }
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.callout.weight(.semibold))
            .foregroundStyle(Color(nsColor: .secondaryLabelColor))
    }

    private func templateRow(_ kind: LayoutTemplate.Kind, name: String? = nil, edited: Bool) -> some View {
        let category: (title: String, icon: String) = switch kind {
        case .note: ("Note", "note.text")
        case .receipt: ("Receipt", "list.bullet.rectangle")
        case .photo: ("Photo", "photo")
        case .research: (kind.title, "magnifyingglass")
        case .news: ("Newspaper", "newspaper")
        case .invoice: ("Invoice", "doc.plaintext")
        case .custom: ("Custom", "square.stack")
        }
        let title = name ?? category.title
        return Label(title, systemImage: category.icon)
            .lineLimit(1)
            .truncationMode(.middle)
            .badge(edited ? Text("Edited") : nil)
            .help(title)
    }

    private var printerButton: some View {
        let name = printer.selectedDevice?.name
        let caption = printerCaption
        return Button { showPrinters = true } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name ?? "Printer Setup")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .truncationMode(.middle)
                    Text(caption)
                        .font(.caption).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            } icon: {
                Image(systemName: "printer")
            }
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Printer Setup")
        .accessibilityValue("\(name ?? "No printer selected"), \(caption)")
        .accessibilityIdentifier("sidebarPrinterSetup")
        .help("\(name ?? "Printer Setup") · Check connection or print a test")
        .disabled(printer.isPrinting)
    }

    private var printerCaption: String {
        if printer.bluetoothUnavailable { return "Check Bluetooth" }
        if printer.isScanning { return "Scanning…" }
        if printer.isChecking { return "Checking connection…" }
        if printer.awaitingStatus { return "Waiting for status…" }
        if printer.isPrinting { return "Sending print…" }
        if case .checkPaper = printer.lastResult { return "Check paper" }
        return printer.selectedID == nil ? "Choose a printer" : "Connects on print"
    }
}
