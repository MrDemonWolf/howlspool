//
//  TemplateEditor.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

struct TemplateEditor: View {
    @Binding var draft: LayoutTemplate
    @Binding var pane: EditorPane
    let isSaved: Bool
    let saveIssue: String?
    let canReview: Bool
    let assets: AssetLibrary
    let save: (LayoutTemplate, Bool) throws -> Void
    let remove: () throws -> Void
    let review: (LayoutRaster) -> Void
    var presetPicker: PresetPicker? = nil

    @State private var raster: LayoutRaster?
    @State private var rendered: LayoutTemplate?
    @State private var renderIssue: String?
    @State private var issue: String?
    @State private var assetTarget: AssetTarget?
    @State private var confirmingRemoval = false
    @State private var editingBody = false

    enum EditorPane: Hashable {
        case edit, format, preview
    }

    struct PresetPicker {
        let options: [LayoutTemplate]
        let selection: Binding<UUID>
    }

    private enum AssetTarget: Hashable, Identifiable {
        case template, block(UUID)
        var id: Self { self }
    }

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 680
            VStack(spacing: 0) {
                header
                Divider()
                if pane == .preview {
                    preview
                } else if compact {
                    VStack(spacing: 0) {
                        editor
                        if let renderIssue, rendered == draft {
                            Label(renderIssue, systemImage: "exclamationmark.triangle")
                                .font(.callout)
                                .padding(.horizontal, 20)
                                .padding(.bottom, 12)
                        }
                    }
                } else {
                    HStack(spacing: 0) {
                        editor.frame(width: min(520, geometry.size.width * 0.52))
                        Divider()
                        preview
                    }
                }
            }
        }
        .task(id: draft) { await updatePreview(for: draft) }
        .sheet(item: $assetTarget) { target in
            AssetLibraryView(library: assets, onPick: { asset in
                useArtwork(name: asset.name, png: asset.png, for: target)
            })
        }
        .confirmationDialog("Delete this saved template?", isPresented: $confirmingRemoval) {
            Button("Delete Template", role: .destructive) {
                do { try remove() } catch { issue = error.localizedDescription }
            }
        }
        .alert("HowlSpool", isPresented: Binding(
            get: { issue != nil }, set: { if !$0 { issue = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(issue ?? "")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(draft.name.isEmpty ? draft.kind.title : draft.name)
                    .font(.title2.bold())
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                saveActions
            }
            HStack(spacing: 8) {
                Picker("Editor pane", selection: $pane) {
                    Text("Edit").tag(EditorPane.edit)
                    Text("Format").tag(EditorPane.format)
                    Text("Preview").tag(EditorPane.preview)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 224, alignment: .leading)
                .accessibilityIdentifier("editorMode")
                Spacer(minLength: 8)
                if let presetPicker {
                    Text("Layout").font(.callout).foregroundStyle(.secondary)
                    Picker("Starting layout", selection: presetPicker.selection) {
                        ForEach(presetPicker.options) { option in
                            Text(option.name).tag(option.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(width: 184)
                    .help("Switch layouts here. Edits to each layout stay in this session.")
                    .accessibilityIdentifier("editorPresetPicker")
                }
            }
            .frame(minHeight: 24)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.bar)
    }

    private var saveActions: some View {
        HStack(spacing: 8) {
            Button {
                saveTemplate(asCopy: !isSaved)
            } label: {
                SetupActionLabel(title: isSaved ? "Save Changes" : "Save Template",
                                 alternatives: ["Save Changes", "Save Template"], systemImage: "square.and.arrow.down")
            }
            .keyboardShortcut("s", modifiers: .command)
            .disabled(saveIssue != nil)
            .accessibilityIdentifier("editorSave")

            Menu {
                Button("Save as New Template") { saveTemplate(asCopy: true) }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                Divider()
                Button("Delete Saved Template…", role: .destructive) { confirmingRemoval = true }
            } label: {
                Label("More Template Actions", systemImage: "ellipsis.circle")
            }
            .labelStyle(.iconOnly)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(isSaved ? "Save a copy or delete this template" : "Save this template to enable more actions")
            .disabled(!isSaved || saveIssue != nil)
            .accessibilityIdentifier("editorMore")

            Button("Review Print", systemImage: "printer") {
                guard rendered == draft, let raster else { return }
                review(raster)
            }
            .buttonStyle(.borderedProminent)
            .fixedSize()
            .keyboardShortcut("p", modifiers: .command)
            .disabled(!canReview || rendered != draft || raster == nil)
            .accessibilityIdentifier("editorReview")
            .help("Check the layout, paper length and printer before sending")
        }
    }

    private var preview: some View {
        PreviewPane(
            raster: rendered?.id == draft.id ? raster : nil,
            issue: rendered == draft ? renderIssue : nil,
            isUpdating: rendered != draft
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var editor: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let saveIssue {
                    Label(saveIssue, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                }
                if pane == .format {
                    formatting
                } else {
                    content
                }
            }
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: 520, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(pane)
        .id(draft.id)
        .accessibilityIdentifier("templateEditor")
    }

    @ViewBuilder private var content: some View {
        field("Template name", text: $draft.name)
        Divider()
        if draft.kind == .news {
            HStack(spacing: 12) {
                field("Masthead", text: detail(\.reference))
                field("Date", text: detail(\.date))
                    .frame(width: 118)
            }
        }
        if draft.kind == .photo { artworkSection }
        if draft.kind != .custom { field(headingLabel, text: $draft.title) }
        switch draft.kind {
        case .note, .photo:
            WritingField(title: draft.kind == .photo ? "Caption" : "Note", text: $draft.body)
        case .receipt:
            receiptFields
            WritingField(title: "Footer", text: $draft.body, height: 58)
        case .research:
            field("Source", text: detail(\.reference), hint: "Author, title, page or URL")
            field("Recorded", text: detail(\.date))
            WritingField(title: "Finding", text: $draft.body)
            WritingField(title: "Evidence", text: detail(\.secondary))
            WritingField(title: "Next step", text: detail(\.followUp))
        case .news:
            field("Deck (optional)", text: detail(\.followUp), hint: "A short summary below the headline")
            field("Byline", text: detail(\.secondary))
            WritingField(title: "Story", text: $draft.body)
        case .invoice:
            HStack(spacing: 12) {
                field("Invoice number", text: detail(\.reference))
                field("Issued", text: detail(\.date))
            }
            HStack(spacing: 12) {
                field("From", text: detail(\.secondary))
                field("To", text: detail(\.followUp))
            }
            receiptFields
            WritingField(title: "Payment note", text: $draft.body, height: 58)
        case .custom:
            CustomBlocksEditor(blocks: Binding(
                get: { draft.blocks ?? [] },
                set: { draft.blocks = $0 }
            )) { assetTarget = .block($0) }
        }
        if draft.kind != .custom && draft.kind != .photo {
            Divider()
            artworkSection
        }
    }

    private func field(_ title: String, text: Binding<String>, hint: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.callout.weight(.medium))
            TextField(title, text: text, prompt: hint.map { Text($0) })
                .controlSize(.large)
        }
    }

    @ViewBuilder private var formatting: some View {
        if draft.kind == .news {
            SetupCard {
                NewspaperOptions(style: Binding(get: { draft.newsStyle ?? .classic }, set: { draft.newsStyle = $0 }))
            }
        }
        SetupCard {
            Text("Darkness").font(.headline)
            Picker("Darkness", selection: $draft.darkness) {
                ForEach(LayoutTemplate.Darkness.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            Text("Adjusts the black pixels in the preview. Printer heat stays the same.")
                .font(.callout).foregroundStyle(.secondary)
        }
        SetupCard {
            Text("Paper padding").font(.headline)
            DotControl(title: "Side padding", value: $draft.horizontalPadding, range: LayoutTemplate.paddingRange)
            DotControl(title: "Top & bottom", value: $draft.verticalPadding, range: LayoutTemplate.paddingRange)
            let sides = PrinterProtocol.millimeters(forDots: draft.horizontalPadding)
            let ends = PrinterProtocol.millimeters(forDots: draft.verticalPadding)
            Text("About \(sides, format: .number.precision(.fractionLength(1))) mm on each side and \(ends, format: .number.precision(.fractionLength(1))) mm at each end.")
                .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
        }
        if draft.kind == .custom {
            Label("Change the font of each text block under Edit.", systemImage: "textformat")
                .font(.callout).foregroundStyle(.secondary)
        } else {
            SetupCard {
                Text("Typography").font(.headline)
                Picker("Text style", selection: $editingBody) {
                    Text(headingLabel).tag(false)
                    Text(draft.kind.usesLineItems ? "Items and totals" : "Body").tag(true)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                FontOptions(font: editingBody ? $draft.bodyFont : $draft.titleFont,
                            showAlignment: !editingBody || !draft.kind.usesLineItems)
            }
        }
        if draft.kind != .custom, let artwork = draft.printableArtwork {
            SetupCard {
                Text("Image or logo").font(.headline)
                ArtworkOptions(artwork: Binding(
                    get: { draft.printableArtwork ?? artwork },
                    set: {
                        draft.artwork = $0
                        draft.photo = nil
                    }
                ), includesPlacement: true)
            }
        }
    }

    private var artworkSection: some View {
        let artwork = draft.printableArtwork
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Image or logo").font(.headline)
                Spacer()
                Button { assetTarget = .template } label: {
                    SetupActionLabel(title: artwork == nil ? "Choose Artwork…" : "Change Artwork…",
                                     alternatives: ["Choose Artwork…", "Change Artwork…"], systemImage: "photo")
                }
            }
            HStack {
                Text(artwork?.name ?? "No artwork selected").foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button("Remove Artwork", role: .destructive) {
                    draft.artwork = nil
                    draft.photo = nil
                }
                .disabled(artwork == nil)
                .opacity(artwork == nil ? 0 : 1)
                .accessibilityHidden(artwork == nil)
            }
        }
    }

    private func useArtwork(name: String, png: Data, for target: AssetTarget) {
        switch target {
        case .template:
            var artwork = draft.printableArtwork ?? LayoutArtwork(
                name: name, png: png,
                size: draft.kind == .photo ? .full : .small,
                mode: draft.kind == .photo ? .dithered : .crisp
            )
            artwork.name = name
            artwork.png = png
            draft.artwork = artwork
            draft.photo = nil
        case .block(let id):
            guard let index = draft.blocks?.firstIndex(where: { $0.id == id }) else { return }
            var artwork = draft.blocks?[index].artwork ?? LayoutArtwork(name: name, png: png, size: .medium)
            artwork.name = name
            artwork.png = png
            draft.blocks?[index].artwork = artwork
        }
    }

    private var receiptFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Items").font(.headline)
                Spacer()
                Picker("Currency", selection: $draft.currencyCode) {
                    ForEach(LayoutTemplate.currencies, id: \.self) { Text($0).tag($0) }
                }
                .fixedSize()
            }
            if !draft.items.isEmpty {
                HStack {
                    Text("Description")
                    Spacer()
                    Text("Price").padding(.trailing, 24)
                }
                .font(.callout.weight(.medium))
            }
            ForEach($draft.items) { $item in
                HStack {
                    TextField("Item", text: $item.name)
                        .accessibilityLabel("Item description")
                    TextField("Price", text: $item.amount)
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 82)
                        .accessibilityLabel("Item price")
                    Button(role: .destructive) {
                        draft.items.removeAll { $0.id == item.id }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .accessibilityLabel("Remove item \(item.name)")
                    .help("Remove item")
                    .buttonStyle(.borderless)
                }
            }
            Button("Add Item", systemImage: "plus") {
                draft.items.append(LayoutItem(name: "", amount: "0"))
            }
            .disabled(draft.items.count >= 24)
            Text("Use a period for decimals, such as 3.50.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var headingLabel: String {
        switch draft.kind {
        case .research: "Topic"
        case .news: "Headline"
        default: "Heading"
        }
    }

    private func detail(_ field: WritableKeyPath<LayoutDetails, String>) -> Binding<String> {
        Binding(
            get: { draft.details?[keyPath: field] ?? "" },
            set: { text in
                var details = draft.details ?? LayoutDetails()
                details[keyPath: field] = text
                draft.details = details
            }
        )
    }

    private func updatePreview(for snapshot: LayoutTemplate) async {
        do {
            if rendered?.id == snapshot.id {
                try await Task.sleep(for: .milliseconds(120))
            }
            let worker = Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                return try LayoutRenderer.render(snapshot)
            }
            let image = try await withTaskCancellationHandler {
                try await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled, draft == snapshot else { return }
            rendered = snapshot
            raster = image
            renderIssue = nil
        } catch is CancellationError {
            // A newer edit owns the preview.
        } catch {
            guard !Task.isCancelled, draft == snapshot else { return }
            rendered = snapshot
            raster = nil
            renderIssue = error.localizedDescription
        }
    }

    private func saveTemplate(asCopy: Bool) {
        do {
            var named = draft
            named.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !named.name.isEmpty, named.name.count <= 80 else {
                issue = "Enter a template name between 1 and 80 characters."
                return
            }
            try save(named, asCopy)
        } catch { issue = error.localizedDescription }
    }
}

private struct WritingField: View {
    let title: String
    @Binding var text: String
    var height: CGFloat = 104
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.callout.weight(.medium))
            TextEditor(text: $text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .focused($focused)
                .accessibilityLabel(title)
                .padding(6)
                .frame(height: height)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
                .overlay {
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(focused ? Color.accentColor : Color(nsColor: .separatorColor),
                                lineWidth: focused ? 2 : 1)
                        .allowsHitTesting(false)
                }
        }
    }
}

private struct DotControl: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 92, alignment: .leading)
            Slider(value: Binding(get: { Double(value) }, set: { value = Int($0.rounded()) }),
                   in: Double(range.lowerBound)...Double(range.upperBound)) {
                Text(title)
            }
            .labelsHidden()
            .accessibilityValue("\(value) dots")
            Text("\(value) dots")
                .monospacedDigit()
                .frame(width: 53, alignment: .trailing)
            Stepper(title, value: $value, in: range)
                .labelsHidden()
                .accessibilityValue("\(value) dots")
        }
    }
}

struct FontOptions: View {
    @Binding var font: LayoutFont
    var showAlignment = true
    @State private var choosingFace = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                choosingFace = true
            } label: {
                HStack {
                    Image(systemName: "textformat")
                    Text(font.postScriptName).lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").foregroundStyle(.secondary)
                }
            }
            .controlSize(.large)
            .accessibilityLabel("Choose typeface, \(font.postScriptName)")
            .sheet(isPresented: $choosingFace) {
                FontChooser(selected: $font.postScriptName)
            }
            DotControl(title: "Size", value: $font.size, range: 12...72)
            DotControl(title: "Line spacing", value: $font.lineSpacing, range: 0...20)
            if showAlignment {
                Picker("Alignment", selection: $font.alignment) {
                    ForEach(LayoutFont.Alignment.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
    }
}

private struct FontChooser: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selected: String
    @State private var query = ""
    @State private var fonts: [LayoutFontChoice] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Installed Fonts").font(.title2.bold())
            TextField("Search faces", text: $query)
                .textFieldStyle(.roundedBorder)
            List(filteredFonts) { choice in
                Button {
                    selected = choice.id
                    dismiss()
                } label: {
                    HStack {
                        Text(choice.title).lineLimit(1)
                        Spacer()
                        Text("Aa 123")
                            .font(.custom(choice.id, size: 17))
                            .lineLimit(1)
                            .accessibilityHidden(true)
                        if choice.id == selected { Image(systemName: "checkmark") }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Button("Cancel", role: .cancel) { dismiss() }
        }
        .padding(20)
        .frame(width: 430, height: 460)
        .task {
            fonts = await Task.detached(priority: .userInitiated) {
                LayoutRenderer.installedFonts()
            }.value
        }
    }

    private var filteredFonts: [LayoutFontChoice] {
        query.isEmpty ? fonts : fonts.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query)
        }
    }
}
