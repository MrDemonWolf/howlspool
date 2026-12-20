//
//  TemplateLibrary.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Observation

@MainActor
@Observable
final class TemplateLibrary {
    private struct Archive: Codable {
        let version: Int
        let templates: [LayoutTemplate]
    }

    let starters = LayoutTemplate.Kind.starters.flatMap(LayoutTemplate.presets)
    private(set) var templates: [LayoutTemplate] = []
    private(set) var loadIssue: String?
    private var drafts: [UUID: LayoutTemplate] = [:]
    private let file: URL

    init(file: URL = URL.applicationSupportDirectory
        .appending(path: "HowlSpool/templates.json")) {
        self.file = file
        do {
            let archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: file))
            guard archive.version == 1,
                  Set(archive.templates.map(\.id)).count == archive.templates.count else {
                throw LibraryError.unreadable
            }
            templates = archive.templates
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return
        } catch {
            loadIssue = "The template library could not be read. The original file is still in Application Support. Saving is paused."
        }
    }

    subscript(draft original: LayoutTemplate) -> LayoutTemplate {
        get { drafts[original.id] ?? original }
        set { drafts[original.id] = newValue == original ? nil : newValue }
    }

    var editedIDs: Set<UUID> { Set(drafts.keys) }

    @discardableResult
    func save(_ draft: LayoutTemplate, asCopy: Bool = false) throws -> UUID {
        var template = draft
        if asCopy { template.id = UUID() }
        var updated = templates
        if let index = updated.firstIndex(where: { $0.id == template.id }) {
            updated[index] = template
        } else {
            updated.append(template)
        }
        try replace(with: updated)
        drafts[draft.id] = nil
        return template.id
    }

    func remove(_ id: UUID) throws {
        try replace(with: templates.filter { $0.id != id })
        drafts[id] = nil
    }

    private func replace(with updated: [LayoutTemplate]) throws {
        guard loadIssue == nil else { throw LibraryError.unreadable }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(Archive(version: 1, templates: updated))
        try data.write(to: file, options: .atomic)
        templates = updated
    }

    private enum LibraryError: LocalizedError {
        case unreadable

        var errorDescription: String? {
            "HowlSpool could not read the existing template library. The original file was preserved."
        }
    }
}
