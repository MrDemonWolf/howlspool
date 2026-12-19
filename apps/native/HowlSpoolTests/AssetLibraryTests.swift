//
//  AssetLibraryTests.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import HowlSpool

@MainActor
@Suite("Image library")
struct AssetLibraryTests {
    @Test func builtInStampsFitTheRenderer() throws {
        let stamps = BuiltInArtwork.images
        #expect(stamps.count == 3)
        #expect(Set(stamps.map(\.id)).count == 3)
        for stamp in stamps {
            let image = try LayoutRenderer.decodeSavedPhoto(stamp.png)
            #expect(image.width > 0 && image.width <= 352)
            #expect(image.height > 0 && image.height <= 256)
        }
    }

    @Test func importSkipsDuplicatesAndDamagedFilesAndCanReopen() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let input = directory.appending(path: "Paw stamp.png")
        let invalid = directory.appending(path: "Damaged.jpg")
        let file = directory.appending(path: "assets.json")
        let stamp = try #require(BuiltInArtwork.images.first)
        try stamp.png.write(to: input)
        try Data("Not an image".utf8).write(to: invalid)

        let library = AssetLibrary(file: file)
        #expect(library.canImport)
        let report = try await library.importImages([input, input, invalid])
        #expect(report.imported == 1)
        #expect(report.skipped == 2)
        #expect(report.firstError != nil)
        let asset = try #require(library.imported.first)
        #expect(asset.name == "Paw stamp")
        #expect(AssetLibrary(file: file).imported == [asset])

        try library.remove(asset.id)
        #expect(AssetLibrary(file: file).imported.isEmpty)
        #expect(library.builtIns == BuiltInArtwork.images)
    }

    @Test func unknownArchiveIsPreservedBeforeImport() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        let archive = Data(#"{"version":2,"images":[]}"#.utf8)
        try archive.write(to: file)

        let library = AssetLibrary(file: file)
        #expect(library.loadIssue != nil)
        #expect(!library.canImport)
        await #expect(throws: (any Error).self) { try await library.importImages([file]) }
        #expect(try Data(contentsOf: file) == archive)
    }
}
