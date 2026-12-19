//
//  AssetLibrary.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Observation

struct PrintAsset: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let png: Data
}

@MainActor
@Observable
final class AssetLibrary {
    private struct Archive: Codable {
        let version: Int
        let images: [PrintAsset]
    }

    struct ImportReport: Sendable {
        var imported = 0
        var skipped = 0
        var firstError: String?
    }

    static let capacity = 48
    private static let maximumArchiveBytes = 17 * 1024 * 1024

    let builtIns = BuiltInArtwork.images
    private(set) var imported: [PrintAsset] = []
    private(set) var isImporting = false
    private(set) var loadIssue: String?

    private let file: URL

    var canImport: Bool { loadIssue == nil && !isImporting && imported.count < Self.capacity }

    init(file: URL = URL.applicationSupportDirectory.appending(path: "HowlSpool/assets.json")) {
        self.file = file
        do {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            guard let bytes = try handle.read(upToCount: Self.maximumArchiveBytes + 1),
                  bytes.count <= Self.maximumArchiveBytes else { throw LibraryError.unreadable }
            let archive = try JSONDecoder().decode(Archive.self, from: bytes)
            guard archive.version == 1,
                  archive.images.count <= Self.capacity,
                  Set(archive.images.map(\.id)).count == archive.images.count,
                  archive.images.allSatisfy({ UUID(uuidString: $0.id) != nil && (1...80).contains($0.name.count) })
            else { throw LibraryError.unreadable }
            for image in archive.images { _ = try LayoutRenderer.decodeSavedPhoto(image.png) }
            imported = archive.images
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return
        } catch {
            loadIssue = LibraryError.unreadable.localizedDescription
        }
    }

    func importImages(_ urls: [URL]) async throws -> ImportReport {
        guard canImport else { throw LibraryError.unavailable }
        isImporting = true
        defer { isImporting = false }

        let batch = Array(urls.prefix(Self.capacity))
        let prepared = await Task.detached(priority: .userInitiated) {
            batch.map { url in
                Result {
                    let png = try LayoutRenderer.importPhoto(url)
                    let filename = url.deletingPathExtension().lastPathComponent
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let name = filename.isEmpty ? "Imported image" : String(filename.prefix(80))
                    return PrintAsset(id: UUID().uuidString, name: name, png: png)
                }
            }
        }.value

        var report = ImportReport(skipped: urls.count - batch.count)
        var images = imported
        var known = Set(images.map(\.png))
        for result in prepared {
            switch result {
            case .success(let image):
                guard images.count < Self.capacity, known.insert(image.png).inserted else {
                    report.skipped += 1
                    continue
                }
                images.append(image)
                report.imported += 1
            case .failure(let error):
                report.skipped += 1
                if report.firstError == nil { report.firstError = error.localizedDescription }
            }
        }
        if report.imported > 0 { try replace(with: images) }
        return report
    }

    func remove(_ id: PrintAsset.ID) throws {
        guard imported.contains(where: { $0.id == id }) else { return }
        try replace(with: imported.filter { $0.id != id })
    }

    private func replace(with images: [PrintAsset]) throws {
        guard loadIssue == nil else { throw LibraryError.unreadable }
        let data = try JSONEncoder().encode(Archive(version: 1, images: images))
        guard data.count <= Self.maximumArchiveBytes else { throw LibraryError.unavailable }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        imported = images
    }

    private enum LibraryError: LocalizedError {
        case unreadable, unavailable

        var errorDescription: String? {
            switch self {
            case .unreadable: "HowlSpool couldn’t read the image library. The existing file was kept in Application Support."
            case .unavailable: "The image library is full, busy, or unavailable."
            }
        }
    }
}
