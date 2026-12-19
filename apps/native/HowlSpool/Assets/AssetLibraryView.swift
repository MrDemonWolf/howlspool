import SwiftUI
import UniformTypeIdentifiers

struct AssetLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    let library: AssetLibrary
    let onPick: ((PrintAsset) -> Void)?

    @State private var choosing = false
    @State private var pendingRemoval: PrintAsset?
    @State private var status: String?
    @State private var issue: String?

    init(library: AssetLibrary, onPick: ((PrintAsset) -> Void)? = nil) {
        self.library = library
        self.onPick = onPick
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if let issue = library.loadIssue {
                Label(issue, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .padding([.horizontal, .bottom], 20)
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    gallery("Built-in artwork", images: library.builtIns, removable: false)
                    if library.imported.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Imported images").font(.headline)
                            Text("Import PNG, JPEG, or HEIC files to use them in any layout.")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        gallery("Imported images", images: library.imported, removable: true)
                    }
                }
                .padding(20)
            }
        }
        .frame(minWidth: 440, minHeight: 440)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.png, .jpeg, .heic], allowsMultipleSelection: true) { result in
            Task { await importFiles(result) }
        }
        .confirmationDialog("Remove this image?", isPresented: removalPresented, presenting: pendingRemoval) { image in
            Button("Remove Image", role: .destructive) {
                do {
                    try library.remove(image.id)
                    status = "Image removed."
                } catch { issue = error.localizedDescription }
            }
        } message: { image in
            Text("Saved layouts keep their own copy of \(image.name).")
        }
        .alert("Image Library", isPresented: Binding(
            get: { issue != nil }, set: { if !$0 { issue = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(issue ?? "")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                Text(onPick == nil ? "Assets" : "Choose Artwork")
                    .font(.title2.bold())
                Spacer()
                if library.isImporting {
                    ProgressView().controlSize(.small).accessibilityLabel("Importing images")
                }
                Button("Import Images…", systemImage: "plus") { choosing = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(!library.canImport)
                if onPick != nil {
                    Button("Cancel", role: .cancel) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
            }
            Text(status ?? "Imported images are stored on this Mac.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if library.imported.count >= AssetLibrary.capacity {
                Text("Remove an imported image to free a spot.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
    }

    private var removalPresented: Binding<Bool> {
        Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } })
    }

    private func gallery(_ title: String, images: [PrintAsset], removable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 124), spacing: 14)], spacing: 14) {
                ForEach(images) { image in
                    VStack(alignment: .leading, spacing: 8) {
                        if let onPick {
                            Button {
                                onPick(image)
                                dismiss()
                            } label: {
                                tile(image)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Use \(image.name)")
                        } else {
                            tile(image)
                        }
                        if removable {
                            Button("Remove", systemImage: "trash") { pendingRemoval = image }
                                .buttonStyle(.borderless)
                                .font(.caption)
                                .accessibilityLabel("Remove \(image.name)")
                        }
                    }
                }
            }
        }
    }

    private func tile(_ asset: PrintAsset) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Group {
                if let image = NSImage(data: asset.png) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .padding(8)
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(.black)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 80)
            .background(.white, in: RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
            Text(asset.name)
                .font(.callout.weight(.medium))
                .lineLimit(1)
        }
        .padding(8)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .help(asset.name)
    }

    private func importFiles(_ result: Result<[URL], any Error>) async {
        do {
            let report = try await library.importImages(result.get())
            let noun = report.imported == 1 ? "image" : "images"
            status = "Imported \(report.imported) \(noun)."
            if report.skipped > 0 {
                status = "\(status ?? "") Skipped \(report.skipped)."
            }
            if let error = report.firstError { issue = error }
        } catch let error as CocoaError where error.code == .userCancelled {
            return
        } catch {
            issue = error.localizedDescription
        }
    }
}
