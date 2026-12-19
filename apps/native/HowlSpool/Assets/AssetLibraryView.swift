//
//  AssetLibraryView.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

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
                    if library.loadIssue == nil {
                        gallery("Imported images", images: library.imported, removable: true)
                    }
                }
                .padding(20)
            }
        }
        .frame(minWidth: onPick == nil ? nil : 440, idealWidth: 560,
               minHeight: onPick == nil ? nil : 440, idealHeight: 500)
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
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(onPick == nil ? "Assets" : "Choose Artwork")
                    .font(.title2.weight(.semibold))
                Spacer()
                if library.isImporting {
                    ProgressView().controlSize(.small).accessibilityLabel("Importing images")
                }
                if onPick != nil {
                    Button("Cancel", role: .cancel) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                Button("Import Images…", systemImage: "photo.badge.plus") { choosing = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(!library.canImport)
            }
            Text(status ?? (onPick == nil ? "Open a layout and select Choose Artwork. Imports stay on this Mac."
                                         : "Select an image to add it to your layout. Imports stay on this Mac."))
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var removalPresented: Binding<Bool> {
        Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } })
    }

    private func gallery(_ title: String, images: [PrintAsset], removable: Bool) -> some View {
        let columns = removable ? [GridItem(.adaptive(minimum: 120), spacing: 14)]
                                : Array(repeating: GridItem(.flexible(), spacing: 14), count: images.count)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                if removable {
                    Spacer()
                    Text("\(images.count) of \(AssetLibrary.capacity)")
                        .monospacedDigit().font(.callout).foregroundStyle(.secondary)
                }
            }
            if removable && images.isEmpty {
                Button {
                    choosing = true
                } label: {
                    Label("Add PNG, JPEG or HEIC files to reuse across layouts.", systemImage: "photo.on.rectangle")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 66)
                        .padding(12)
                        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!library.canImport)
            } else if removable && images.count >= AssetLibrary.capacity {
                Text("Remove an imported image to free a spot.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(images) { image in
                    VStack(spacing: 6) {
                        if let onPick {
                            Button {
                                onPick(image)
                                dismiss()
                            } label: {
                                tile(image, removable: removable)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Use \(image.name)")
                            .help("Add \(image.name) to this layout")
                        } else {
                            tile(image, removable: removable)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if removable {
                            Button("Remove", systemImage: "trash") { pendingRemoval = image }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                                .help("Remove \(image.name)…")
                                .accessibilityLabel("Remove \(image.name)")
                        }
                    }
                }
            }
        }
    }

    private func tile(_ asset: PrintAsset, removable: Bool) -> some View {
        VStack(spacing: 6) {
            Group {
                if let image = NSImage(data: asset.png) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .padding(14)
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(.black)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 100)
            .background(.white, in: RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor)) }
            .accessibilityHidden(true)
            Text(asset.name)
                .font(.callout.weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: removable ? .leading : .center)
                .padding(.trailing, removable ? 26 : 0)
        }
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
