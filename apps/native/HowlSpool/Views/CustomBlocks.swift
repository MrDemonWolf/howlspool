import SwiftUI

struct ArtworkOptions: View {
    @Binding var artwork: LayoutArtwork
    var includesPlacement = false

    var body: some View {
        LabeledContent("Artwork", value: artwork.name)
        Picker("Size", selection: $artwork.size) {
            ForEach(LayoutArtwork.Size.allCases) { Text($0.title).tag($0) }
        }
        Picker("Print style", selection: $artwork.mode) {
            ForEach(LayoutTemplate.PhotoMode.allCases) { Text($0.title).tag($0) }
        }
        if includesPlacement {
            Picker("Position", selection: $artwork.placement) {
                ForEach(LayoutArtwork.Placement.allCases) { Text($0.title).tag($0) }
            }
        }
    }
}

struct CustomBlocksEditor: View {
    @Binding var blocks: [LayoutBlock]
    let chooseArtwork: (UUID) -> Void

    var body: some View {
        Section("Blocks") {
            ForEach($blocks) { $block in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(block.kind.title).font(.headline)
                        Spacer()
                        blockActions(block)
                    }
                    switch block.kind {
                    case .text:
                        TextField("Text", text: $block.text, axis: .vertical).lineLimit(2...6)
                        DisclosureGroup("Typography") { FontOptions(font: $block.font) }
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
                .padding(.vertical, 4)
            }
            Menu("Add Block", systemImage: "plus") {
                ForEach(LayoutBlock.Kind.allCases) { kind in
                    Button(kind.title) { blocks.append(LayoutBlock(kind: kind)) }
                }
            }
            .disabled(blocks.count >= LayoutBlock.limit)
        }
    }

    private func blockActions(_ block: LayoutBlock) -> some View {
        HStack(spacing: 12) {
            Button { move(block.id, by: -1) } label: { Image(systemName: "arrow.up") }
                .accessibilityLabel("Move \(block.kind.title) up")
                .disabled(blocks.first?.id == block.id)
            Button { move(block.id, by: 1) } label: { Image(systemName: "arrow.down") }
                .accessibilityLabel("Move \(block.kind.title) down")
                .disabled(blocks.last?.id == block.id)
            Button(role: .destructive) {
                blocks.removeAll { $0.id == block.id }
            } label: {
                Image(systemName: "minus.circle")
            }
            .accessibilityLabel("Remove \(block.kind.title) block")
        }
        .buttonStyle(.borderless)
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let index = blocks.firstIndex(where: { $0.id == id }),
              blocks.indices.contains(index + offset) else { return }
        blocks.swapAt(index, index + offset)
    }
}
