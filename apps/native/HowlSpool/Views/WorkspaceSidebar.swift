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
    let editedIDs: Set<UUID>
    let printer: PrinterController
    let pendingCount: Int

    var body: some View {
        List(selection: $selection) {
            Section(header: heading("Templates")) {
                ForEach(library.starters) { template in
                    templateRow(template)
                        .tag(Selection.starter(template.kind))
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
                        templateRow(template)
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

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.callout.weight(.semibold))
            .foregroundStyle(Color(nsColor: .secondaryLabelColor))
    }

    private func templateRow(_ template: LayoutTemplate) -> some View {
        Label(template.name, systemImage: icon(for: template.kind))
            .lineLimit(1)
            .truncationMode(.middle)
            .badge(editedIDs.contains(template.id) ? Text("Edited") : nil)
            .help(template.name)
    }

    private var printerButton: some View {
        Button { showPrinters = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "printer.fill")
                    .font(.title3)
                    .foregroundStyle(Color(red: 15/255, green: 172/255, blue: 237/255))
                    .frame(width: 34, height: 34)
                    .background(Color(red: 9/255, green: 21/255, blue: 51/255), in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 3) {
                    Text(printer.selectionName ?? "Printer Setup").font(.headline).lineLimit(1)
                    Text(printer.bluetoothUnavailable ? "Check Bluetooth" :
                         printer.selectedID == nil ? "Choose a printer" : "Connects on print")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
            }
            .padding(14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Printer Setup")
        .accessibilityValue(printer.selectionName ?? "No printer selected")
        .help("Printer Setup · Check connection or print a test")
        .disabled(printer.isPrinting)
    }

    private func icon(for kind: LayoutTemplate.Kind) -> String {
        switch kind {
        case .note: "note.text"
        case .receipt: "list.bullet.rectangle"
        case .photo: "photo"
        case .research: "magnifyingglass"
        case .news: "newspaper"
        case .invoice: "doc.plaintext"
        case .custom: "square.stack"
        }
    }
}
