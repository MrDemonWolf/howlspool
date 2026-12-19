import SwiftUI

struct TemplateEditor: View {
    @Binding var draft: LayoutTemplate
    let isSaved: Bool
    let saveIssue: String?
    let canPrint: Bool
    let assets: AssetLibrary
    let save: (LayoutTemplate, Bool) throws -> Void
    let remove: () throws -> Void
    let review: (LayoutRaster) -> Void

    @State private var raster: LayoutRaster?
    @State private var rendered: LayoutTemplate?
    @State private var renderIssue: String?
    @State private var issue: String?
    @State private var assetTarget: AssetTarget?
    @State private var confirmingRemoval = false
    @State private var narrowPane = EditorPane.edit
    @State private var previewOnly = false

    private enum EditorPane: Hashable {
        case edit, preview
    }

    private enum AssetTarget: Hashable, Identifiable {
        case template, block(UUID)
        var id: Self { self }
    }

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 665
            VStack(spacing: 0) {
                header(compact: compact)
                if compact {
                    Picker("Editor pane", selection: $narrowPane) {
                        Text("Edit").tag(EditorPane.edit)
                        Text("Preview").tag(EditorPane.preview)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
                Divider()
                if compact {
                    if narrowPane == .edit { form } else { preview }
                } else if previewOnly {
                    preview
                } else {
                    HStack(spacing: 0) {
                        form.frame(width: geometry.size.width * 0.51)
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

    private func header(compact: Bool) -> some View {
        HStack(spacing: 10) {
            Text(draft.kind.title)
                .font(.title2.weight(.semibold))
                .lineLimit(1)
                .layoutPriority(1)
            Spacer(minLength: 8)
            if !compact {
                Button(previewOnly ? "Show Editor" : "Preview Only", systemImage: previewOnly ? "slider.horizontal.3" : "eye") {
                    previewOnly.toggle()
                }
                .labelStyle(.iconOnly)
                .help(previewOnly ? "Show Editor" : "Preview Only")
            }
            Menu {
                if isSaved {
                    Button("Save Changes") { saveTemplate(asCopy: false) }
                        .keyboardShortcut("s", modifiers: .command)
                }
                Button("Save as New Template") { saveTemplate(asCopy: true) }
                    .keyboardShortcut("s", modifiers: isSaved ? [.command, .shift] : .command)
                if isSaved {
                    Divider()
                    Button("Delete Saved Template…", role: .destructive) { confirmingRemoval = true }
                }
            } label: {
                Label("Save Template", systemImage: "folder.badge.plus")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(saveIssue != nil)
            Button("Review Print", systemImage: "printer") {
                guard rendered == draft, let raster else { return }
                review(raster)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("p", modifiers: .command)
            .disabled(!canPrint || rendered != draft || raster == nil)
            .help(canPrint ? "Review one copy" : "Choose a printer in Printer Setup")
        }
        .padding(16)
    }

    private var preview: some View {
        PreviewPane(
            raster: raster,
            issue: rendered == draft ? renderIssue : nil,
            isUpdating: rendered != draft
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var form: some View {
        Form {
            Section("Content") {
                TextField("Template name", text: $draft.name)
                if draft.kind == .news {
                    NewspaperOptions(style: Binding(get: { draft.newsStyle ?? .classic }, set: { draft.newsStyle = $0 }))
                    TextField("Masthead", text: detail(\.reference))
                    TextField("Date", text: detail(\.date))
                }
                if draft.kind != .custom { TextField(headingLabel, text: $draft.title) }
                switch draft.kind {
                case .note, .photo:
                    multiline(draft.kind == .photo ? "Caption" : "Note", text: $draft.body)
                case .receipt:
                    receiptFields
                case .research:
                    TextField("Source", text: detail(\.reference), prompt: Text("Author, title, page or URL"))
                    TextField("Recorded", text: detail(\.date))
                    multiline("Finding", text: $draft.body)
                    multiline("Evidence", text: detail(\.secondary))
                    multiline("Next step", text: detail(\.followUp))
                case .news:
                    multiline("Deck (optional)", text: detail(\.followUp))
                    TextField("Byline", text: detail(\.secondary))
                    multiline("Story", text: $draft.body)
                case .invoice:
                    TextField("Invoice number", text: detail(\.reference))
                    TextField("Issued", text: detail(\.date))
                    TextField("From", text: detail(\.secondary))
                    TextField("To", text: detail(\.followUp))
                    receiptFields
                    multiline("Payment note", text: $draft.body)
                case .custom:
                    EmptyView()
                }
            }
            if draft.kind == .custom {
                CustomBlocksEditor(blocks: Binding(
                    get: { draft.blocks ?? [] },
                    set: { draft.blocks = $0 }
                )) { assetTarget = .block($0) }
            } else {
                artworkSection
                Section("Typography") {
                    DisclosureGroup("Heading") { FontOptions(font: $draft.titleFont) }
                    DisclosureGroup(draft.kind.usesLineItems ? "Items and totals" : "Body") {
                        FontOptions(font: $draft.bodyFont, showAlignment: !draft.kind.usesLineItems)
                    }
                }
            }
            if let saveIssue { Text(saveIssue).foregroundStyle(.secondary) }
        }
        .formStyle(.grouped)
        .accessibilityIdentifier("templateEditor")
    }

    private var artworkSection: some View {
        Section("Image or logo") {
            Button(draft.printableArtwork == nil ? "Choose Artwork…" : "Change Artwork…") {
                assetTarget = .template
            }
            if let original = draft.printableArtwork {
                ArtworkOptions(artwork: Binding(
                    get: { draft.printableArtwork ?? original },
                    set: {
                        draft.artwork = $0
                        draft.photo = nil
                    }
                ), includesPlacement: true)
                Button("Remove Artwork", role: .destructive) {
                    draft.artwork = nil
                    draft.photo = nil
                }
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
        Group {
            Picker("Currency", selection: $draft.currencyCode) {
                ForEach(LayoutTemplate.currencies, id: \.self) { Text($0).tag($0) }
            }
            ForEach($draft.items) { $item in
                HStack {
                    TextField("Item", text: $item.name)
                        .accessibilityLabel("Item description")
                    TextField("Price", text: $item.amount)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 82)
                        .accessibilityLabel("Item price")
                    Button(role: .destructive) {
                        draft.items.removeAll { $0.id == item.id }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .accessibilityLabel("Remove item")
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

    private func multiline(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text, axis: .vertical).lineLimit(2...6)
    }

    private func updatePreview(for snapshot: LayoutTemplate) async {
        do {
            try await Task.sleep(for: .milliseconds(120))
            let worker = Task.detached(priority: .userInitiated) {
                try LayoutRenderer.render(snapshot)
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

struct FontOptions: View {
    @Binding var font: LayoutFont
    var showAlignment = true
    @State private var choosingFace = false

    var body: some View {
        LabeledContent("Typeface") {
            Button(font.postScriptName) { choosingFace = true }
                .accessibilityLabel("Choose typeface, \(font.postScriptName)")
        }
        .sheet(isPresented: $choosingFace) {
            FontChooser(selected: $font.postScriptName)
        }
        Stepper("Size · \(font.size) dots", value: $font.size, in: 12...72)
        Stepper("Line spacing · \(font.lineSpacing) dots", value: $font.lineSpacing, in: 0...20)
        if showAlignment {
            Picker("Alignment", selection: $font.alignment) {
                ForEach(LayoutFont.Alignment.allCases) { Text($0.title).tag($0) }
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
                        Text(choice.title)
                        Spacer()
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
