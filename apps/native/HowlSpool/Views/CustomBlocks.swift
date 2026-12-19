//
//  CustomBlocks.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

struct ArtworkOptions: View {
    @Binding var artwork: LayoutArtwork
    var includesPlacement = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(artwork.name, systemImage: "photo")
                .font(.callout)
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(.secondary)
            Picker("Max width", selection: $artwork.size) {
                ForEach(LayoutArtwork.Size.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .help("Artwork fits inside the paper margins. Smaller images keep their original width.")
            Picker("Print style", selection: $artwork.mode) {
                ForEach(LayoutTemplate.PhotoMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if includesPlacement {
                Picker("Position", selection: $artwork.placement) {
                    ForEach(LayoutArtwork.Placement.allCases) { Text($0.title).tag($0) }
                }
            }
        }
    }
}

struct CustomBlocksEditor: View {
    @Binding var blocks: [LayoutBlock]
    let chooseArtwork: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Blocks").font(.headline)
                Text("\(blocks.count) of \(LayoutBlock.limit)").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Menu("Add Block", systemImage: "plus") {
                    ForEach(LayoutBlock.Kind.allCases) { kind in
                        Button(kind.title) { blocks.append(LayoutBlock(kind: kind)) }
                    }
                }
                .fixedSize()
                .disabled(blocks.count >= LayoutBlock.limit)
            }
            ForEach($blocks) { $block in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(block.kind.title, systemImage: symbol(for: block.kind))
                            .font(.callout.weight(.medium))
                        Spacer()
                        blockActions(block)
                    }
                    switch block.kind {
                    case .text:
                        TextField("Text", text: $block.text, axis: .vertical).lineLimit(2...6)
                            .controlSize(.large)
                        DisclosureGroup {
                            FontOptions(font: $block.font)
                                .padding(.top, 8)
                        } label: {
                            HStack {
                                Text("Typography")
                                Spacer()
                                Text("\(block.font.postScriptName) · \(block.font.size) dots")
                                    .lineLimit(1).foregroundStyle(.secondary)
                            }
                            .font(.callout)
                        }
                    case .divider:
                        Divider()
                    case .image:
                        Button(block.artwork == nil ? "Choose Artwork…" : "Change Artwork…") {
                            chooseArtwork(block.id)
                        }
                        if let artwork = block.artwork {
                            ArtworkOptions(artwork: Binding(
                                get: { block.artwork ?? artwork },
                                set: { block.artwork = $0 }
                            ))
                        }
                    }
                }
                if block.id != blocks.last?.id && block.kind != .divider {
                    Divider()
                }
            }
        }
    }

    private func symbol(for kind: LayoutBlock.Kind) -> String {
        switch kind {
        case .text: "text.alignleft"
        case .divider: "minus"
        case .image: "photo"
        }
    }

    private func blockActions(_ block: LayoutBlock) -> some View {
        HStack(spacing: 12) {
            Button { move(block.id, by: -1) } label: { Image(systemName: "arrow.up") }
                .accessibilityLabel("Move \(block.kind.title) up")
                .help("Move up")
                .disabled(blocks.first?.id == block.id)
            Button { move(block.id, by: 1) } label: { Image(systemName: "arrow.down") }
                .accessibilityLabel("Move \(block.kind.title) down")
                .help("Move down")
                .disabled(blocks.last?.id == block.id)
            Button(role: .destructive) {
                blocks.removeAll { $0.id == block.id }
            } label: {
                Image(systemName: "minus.circle")
            }
            .accessibilityLabel("Remove \(block.kind.title) block")
            .help("Remove block")
        }
        .buttonStyle(.borderless)
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let index = blocks.firstIndex(where: { $0.id == id }),
              blocks.indices.contains(index + offset) else { return }
        blocks.swapAt(index, index + offset)
    }
}
