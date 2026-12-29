//
//  LayoutTests.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import HowlSpool

@Suite("Layout and preview")
struct LayoutTests {
    @Test(arguments: LayoutTemplate.Kind.starters)
    func presetsAreDistinctAndPrintableWithoutEdits(kind: LayoutTemplate.Kind) throws {
        let presets = LayoutTemplate.presets(kind)
        try #require(presets.count == 3)
        #expect(presets.allSatisfy { $0.kind == kind })
        #expect(Set(presets.map(\.name)).count == presets.count)
        #expect(Set(presets.map(\.id)).count == presets.count)
        #expect(presets[0].name == kind.title)
        let rows = try presets.map { preset in
            let raster = try LayoutRenderer.render(preset)
            try verifyPreview(raster)
            #expect(raster.warnings.isEmpty, "\(preset.name) should render with the intended fonts.")
            return raster.rows
        }
        #expect(Set(rows).count == presets.count)
        #expect(try LayoutRenderer.render(.starter(kind)).rows == rows[0])
    }

    @Test func presetsCoverEveryNewsStyleAndItemizeBothInvoices() throws {
        let styles = LayoutTemplate.presets(.news).map { $0.newsStyle ?? .classic }
        #expect(Set(styles) == Set(NewsStyle.allCases))
        let invoices = LayoutTemplate.presets(.invoice)
        let sales = try #require(invoices.first { $0.name == "Sales Invoice" })
        let service = try #require(invoices.first { $0.name == "Service Invoice" })
        let salesText = try LayoutRenderer.render(sales).transcript
        let serviceText = try LayoutRenderer.render(service).transcript
        #expect(salesText.contains("From: North Shore Press\nTo: River Books"))
        #expect(salesText.contains("Art print set: 24.00\nEnamel pin: 8.00\nSticker sheet: 4.50\nTotal (USD): 36.50"))
        #expect(serviceText.contains("From: Cedar Studio\nTo: Harbor Coffee"))
        #expect(serviceText.contains("Logo sketch: 90.00\nPrint setup: 35.00\nFinal proofs: 20.00\nTotal (USD): 145.00"))
    }

    @Test func onlyExplicitImageBlocksRequireArtwork() throws {
        try verifyPreview(LayoutRenderer.render(.starter(.photo)))
        var template = LayoutTemplate.starter(.custom)
        template.blocks = [LayoutBlock(kind: .text, text: "Title"), LayoutBlock(kind: .image)]
        #expect(throws: LayoutError.missingArtwork(2)) { try LayoutRenderer.render(template) }
    }

    @Test(arguments: LayoutTemplate.PhotoMode.allCases)
    func blankArtworkIsCaughtEvenWithVisibleTextAndAnotherImage(mode: LayoutTemplate.PhotoMode) throws {
        func artwork(_ name: String, gray: CGFloat) throws -> LayoutArtwork {
            let source = try #require(CGContext(
                data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 8,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ))
            source.setFillColor(gray: gray, alpha: 1)
            source.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            let png = NSMutableData()
            let destination = try #require(CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, try #require(source.makeImage()), nil)
            try #require(CGImageDestinationFinalize(destination))
            return LayoutArtwork(name: name, png: png as Data, mode: mode)
        }

        var template = LayoutTemplate.starter(.custom)
        template.blocks = [
            LayoutBlock(kind: .text, text: "Title"),
            LayoutBlock(kind: .image, artwork: try artwork("Stamp", gray: 0)),
            LayoutBlock(kind: .image, artwork: try artwork("White logo", gray: 1))
        ]
        #expect(throws: LayoutError.blankArtwork("White logo")) { try LayoutRenderer.render(template) }

        var photo = LayoutTemplate.starter(.photo)
        photo.artwork = try artwork("Pale logo", gray: 0.75)
        if mode == .crisp {
            #expect(throws: LayoutError.blankArtwork("Pale logo")) { try LayoutRenderer.render(photo) }
        } else {
            try verifyPreview(LayoutRenderer.render(photo))
        }
    }

    @Test(arguments: [Int.min, Int.max])
    func invalidSavedNewsFontIsRejectedBeforeSizingTheDeck(size: Int) throws {
        var template = LayoutTemplate.starter(.news)
        template.bodyFont.size = size
        let data = try JSONEncoder().encode(template)
        let saved = try JSONDecoder().decode(LayoutTemplate.self, from: data)
        #expect(throws: LayoutError.fontSize) { try LayoutRenderer.render(saved) }
    }

    @Test(arguments: LayoutTemplate.Kind.starters)
    func starterPreviewMatchesThePackedRaster(kind: LayoutTemplate.Kind) throws {
        let template = LayoutTemplate.starter(kind)
        let raster = try LayoutRenderer.render(template)
        try verifyPreview(raster)
        #expect(raster.height <= PrinterProtocol.maxContentRows)
        #expect(raster.rows.allSatisfy { row in
            row.prefix(2).allSatisfy { $0 == 0 } && row.suffix(2).allSatisfy { $0 == 0 }
        })
    }

    @Test func sidebarGroupsKeepEveryAvailablePrintTypeOnce() {
        typealias Kind = LayoutTemplate.Kind
        #expect(Kind.basicStarters == [.note, .receipt, .photo])
        #expect(Kind.starters == Kind.allCases.filter { $0 != .research })
    }

    @Test func savedResearchRemainsReadableOutsideTheStarterList() throws {
        #expect(!LayoutTemplate.Kind.starters.contains(.research))
        #expect(LayoutTemplate.presets(.research).isEmpty)
        let original = LayoutTemplate.starter(.research)
        let data = try JSONEncoder().encode(original)
        let saved = try JSONDecoder().decode(LayoutTemplate.self, from: data)
        #expect(saved.kind == .research)
        #expect(saved.horizontalPadding == 16)
        #expect(saved.verticalPadding == 14)
        #expect(saved.darkness == .normal)
        #expect(try LayoutRenderer.render(saved).rows == LayoutRenderer.render(original).rows)
    }

    @Test(arguments: [LayoutTemplate.Kind.receipt, .news, .custom])
    func paddingReservesBothSidesAndBothEnds(kind: LayoutTemplate.Kind) throws {
        var template = LayoutTemplate.starter(kind)
        let original = try LayoutRenderer.render(template)
        template.verticalPadding = .min
        #expect(template.verticalPadding == 0)
        #expect(try LayoutRenderer.render(template).height == original.height - 28)
        template.horizontalPadding = .max
        #expect(template.horizontalPadding == 48)
        let narrow = try LayoutRenderer.render(template)
        try verifyPreview(narrow)
        #expect(narrow.rows.allSatisfy { row in
            row.prefix(6).allSatisfy { $0 == 0 } && row.suffix(6).allSatisfy { $0 == 0 }
        })
        template.horizontalPadding = 16
        template.verticalPadding = 14
        #expect(try LayoutRenderer.render(template).rows == original.rows)
    }

    @Test func softwareDarknessChangesTextCoverage() throws {
        var template = LayoutTemplate.starter(.note)
        let counts = try LayoutTemplate.Darkness.allCases.map { tone in
            template.darkness = tone
            return try LayoutRenderer.render(template).rows.joined().reduce(0) { $0 + $1.nonzeroBitCount }
        }
        #expect(counts[0] < counts[1] && counts[1] < counts[2])
    }

    @Test(arguments: LayoutTemplate.PhotoMode.allCases)
    func artworkFitsPaddedWidthAndKeepsBlackAndWhite(mode: LayoutTemplate.PhotoMode) throws {
        let source = try #require(CGContext(
            data: nil, width: 352, height: 44, bitsPerComponent: 8, bytesPerRow: 352,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        for (index, gray) in [CGFloat(0), 0.50, 0.62, 1].enumerated() {
            source.setFillColor(gray: gray, alpha: 1)
            source.fill(CGRect(x: index * 88, y: 0, width: 88, height: 44))
        }
        let png = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(source.makeImage()), nil)
        try #require(CGImageDestinationFinalize(destination))

        var template = LayoutTemplate.starter(.photo)
        template.title = ""
        template.body = ""
        template.artwork = LayoutArtwork(name: "Tone strip", png: png as Data, size: .full, mode: mode)
        template.horizontalPadding = 48
        template.verticalPadding = 0
        let counts = try LayoutTemplate.Darkness.allCases.map { tone in
            template.darkness = tone
            let raster = try LayoutRenderer.render(template)
            try verifyPreview(raster)
            #expect(raster.height == 36 + 7)
            #expect(raster.rows.prefix(36).allSatisfy { row in
                row.prefix(6).allSatisfy { $0 == 0 } && row[7...13].allSatisfy { $0 == 255 }
                    && row.suffix(14).allSatisfy { $0 == 0 }
            })
            return raster.rows.joined().reduce(0) { $0 + $1.nonzeroBitCount }
        }
        #expect(counts[0] < counts[1] && counts[1] < counts[2])
    }

    @Test func newLayoutsPreserveTheirReadingOrder() throws {
        let research = try LayoutRenderer.render(.starter(.research))
        #expect(research.transcript.components(separatedBy: "\n").filter {
            ["Finding", "Evidence", "Next step"].contains($0)
        } == ["Finding", "Evidence", "Next step"])

        let news = try LayoutRenderer.render(.starter(.news))
        #expect(news.transcript.hasPrefix("THE HOWL\n19 Dec 2026\nFirst print rolls out\n"))

        let invoice = try LayoutRenderer.render(.starter(.invoice))
        #expect(invoice.transcript.contains("Layout design: 42.00\nProof strip: 8.50\nTotal (USD): 50.50"))
        #expect(invoice.transcript.contains("From: Studio North\nTo: Pine Press"))
        #expect(Set([research.rows, news.rows, invoice.rows]).count == 3)
    }

    @Test func newspaperStylesChangeTheRasterWhileKeepingTheStory() throws {
        var story = LayoutTemplate.starter(.news)
        let original = try LayoutRenderer.render(story)
        story.newsStyle = .classic
        #expect(try LayoutRenderer.render(story).rows == original.rows)
        story.details?.followUp = "A short deck"
        let styles = try NewsStyle.allCases.map { style in
            story.newsStyle = style
            let raster = try LayoutRenderer.render(story)
            #expect(raster.transcript.contains("First print rolls out\nA short deck\nBy: Workshop desk"))
            try verifyPreview(raster)
            return raster.rows
        }
        #expect(Set(styles).count == NewsStyle.allCases.count)
    }

    @Test func testPrintHasTheProvenPaperDimensions() throws {
        let raster = try LayoutRenderer.testPrint()
        #expect(raster.width == 384)
        #expect(raster.height == 64)
        try verifyPreview(raster)
    }

    @Test func customBlocksRenderInTheirChosenOrder() throws {
        let bundle = Bundle(for: LayoutFixture.self)
        let source = try #require(bundle.url(forResource: "hello-world", withExtension: "png"))
        let image = try LayoutRenderer.importPhoto(source)
        var template = LayoutTemplate.starter(.custom)
        template.blocks = [
            LayoutBlock(kind: .text, text: "Title"),
            LayoutBlock(kind: .image, artwork: LayoutArtwork(name: "Sample mark", png: image)),
            LayoutBlock(kind: .divider),
            LayoutBlock(kind: .text, text: "End")
        ]
        let original = try LayoutRenderer.render(template)
        #expect(original.transcript == "Title\nImage: Sample mark\nEnd")
        template.blocks?.swapAt(0, 3)
        let reordered = try LayoutRenderer.render(template)
        #expect(reordered.transcript == "End\nImage: Sample mark\nTitle")
        #expect(reordered.rows != original.rows)
        try verifyPreview(reordered)
    }

    @Test func streamTicketsUseTheShorterPaperLimit() throws {
        let ticket = try StreamTicketLayout.render(heading: "Raid", body: "A raid brought 12 viewers.")
        #expect(ticket.height + PrinterProtocol.tearRows <= 320)
        #expect(throws: (any Error).self) {
            try StreamTicketLayout.render(heading: "Raid", body: String(repeating: "One line of text.\n", count: 9))
        }
    }

    @Test func savedPrintSettingsApplyToTicketsWithoutCopyingTemplateContent() throws {
        var style = LayoutTemplate.starter(.note)
        let original = try StreamTicketLayout.render(heading: "Raid", body: "12 viewers", style: style)
        style.horizontalPadding = 40
        style.verticalPadding = 18
        style.darkness = .darker
        let saved = try JSONDecoder().decode(LayoutTemplate.self, from: JSONEncoder().encode(style))
        #expect(saved == style)
        let ticket = try StreamTicketLayout.render(heading: "Raid", body: "12 viewers", style: saved)
        #expect(ticket.height == original.height + 8)
        #expect(ticket.transcript == "Raid\n12 viewers")
        #expect(ticket.rows.allSatisfy { row in
            row.prefix(5).allSatisfy { $0 == 0 } && row.suffix(5).allSatisfy { $0 == 0 }
        })
        style.darkness = .lighter
        #expect(try StreamTicketLayout.render(heading: "Raid", body: "12 viewers", style: style).rows != ticket.rows)
        try verifyPreview(ticket)
    }

    @Test func fontSelectionChangesTheDotsAndMissingFacesWarn() throws {
        var template = LayoutTemplate.starter(.note)
        template.titleFont.postScriptName = "Menlo-Bold"
        let menlo = try LayoutRenderer.render(template)
        template.titleFont.postScriptName = "Georgia-Bold"
        let georgia = try LayoutRenderer.render(template)
        #expect(georgia.rows != menlo.rows)
        #expect(menlo.warnings.isEmpty)
        #expect(georgia.warnings.isEmpty)

        let fallback = try LayoutRenderer.render(.starter(.note))
        template.titleFont.postScriptName = "HowlSpool-NonexistentFace"
        let missing = try LayoutRenderer.render(template)
        #expect(missing.warnings.contains { $0.contains(template.titleFont.postScriptName) })
        #expect(missing.rows == fallback.rows)
    }

    @Test func blocksBlankAndOverlongLayouts() {
        var template = LayoutTemplate.starter(.note)
        template.title = ""
        template.body = ""
        #expect(throws: LayoutError.self) { try LayoutRenderer.render(template) }

        template.body = String(repeating: "A line of text\n", count: 100)
        #expect(throws: LayoutError.self) { try LayoutRenderer.render(template) }
    }

    @Test(arguments: ["-1", "3,50", "7.123", "12345678.00"])
    func rejectsUnsupportedReceiptAmounts(amount: String) {
        var template = LayoutTemplate.starter(.receipt)
        template.items[0].amount = amount
        #expect(throws: LayoutError.self) { try LayoutRenderer.render(template) }
    }

    @Test func currencyControlsTheAllowedFraction() throws {
        var template = LayoutTemplate.starter(.receipt)
        template.items = [LayoutItem(name: "Coffee", amount: "1.125")]
        template.currencyCode = "KWD"
        try verifyPreview(LayoutRenderer.render(template))
        template.currencyCode = "JPY"
        #expect(throws: LayoutError.self) { try LayoutRenderer.render(template) }
        template.items[0].amount = "160"
        try verifyPreview(LayoutRenderer.render(template))
    }

    @Test func transparentPhotoImportsAsWhiteAndDamagedFileIsRejected() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        let context = try #require(CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.clear(CGRect(x: 0, y: 0, width: 8, height: 8))
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 4, y: 0, width: 4, height: 8))
        let original = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, original, nil)
        try #require(CGImageDestinationFinalize(destination))

        let normalized = try LayoutRenderer.importPhoto(file)
        let source = try #require(CGImageSourceCreateWithData(normalized as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        try #require(image.width == 8 && image.height == 8)
        #expect(try grayPixels(in: image).prefix(8) == Data([255, 255, 255, 255, 0, 0, 0, 0]))

        var template = LayoutTemplate.starter(.photo)
        template.photo = normalized
        try verifyPreview(LayoutRenderer.render(template))
        try Data("not a PNG".utf8).write(to: file)
        #expect(throws: LayoutError.self) { try LayoutRenderer.importPhoto(file) }
    }

    private func verifyPreview(_ raster: LayoutRaster) throws {
        try #require(raster.width == 384)
        try #require((1...PrinterProtocol.maxContentRows).contains(raster.height))
        try #require(raster.image.width == raster.width)
        try #require(raster.image.height == raster.height)
        try #require(raster.rows.count == raster.height)
        try #require(raster.rows.allSatisfy { $0.count == 48 })
        let expected = raster.rows.flatMap { row in
            row.flatMap { byte in (0..<8).map { bit in UInt8((byte & (1 << bit)) == 0 ? 255 : 0) } }
        }
        let displayed = try grayPixels(in: raster.image)
        #expect(displayed.contains(0))
        #expect(displayed.contains(255))
        #expect(displayed.elementsEqual(expected))
    }
}

private final class LayoutFixture {}

@MainActor
@Suite("Saved templates")
struct TemplateLibraryTests {
    @Test func legacyTemplateLoadsWithoutStructuredDetails() throws {
        let data = Data(#"""
        {
          "id": "14E12A03-A6D3-4F90-999E-870E27D7E613",
          "kind": "note", "name": "Existing note", "title": "Keep this", "body": "Saved already",
          "titleFont": {"postScriptName": "Helvetica-Bold", "size": 38, "lineSpacing": 4, "alignment": "center"},
          "bodyFont": {"postScriptName": "Helvetica", "size": 26, "lineSpacing": 4, "alignment": "leading"},
          "items": [], "currencyCode": "USD", "photoMode": "dithered"
        }
        """#.utf8)
        let template = try JSONDecoder().decode(LayoutTemplate.self, from: data)
        #expect(template.details == nil)
        #expect(template.horizontalPadding == 16 && template.verticalPadding == 14)
        #expect(template.darkness == .normal)
        #expect(try LayoutRenderer.render(template).transcript == "Keep this\nSaved already")
    }

    @Test func savedTemplateReopensWithTheSamePreview() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "templates.json")
        var template = LayoutTemplate.starter(.receipt)
        template.name = "Café template"
        template.horizontalPadding = 24
        template.verticalPadding = 8
        template.darkness = .darker
        template.titleFont.postScriptName = "Georgia-Bold"
        template.items.append(LayoutItem(name: "Tea", amount: "2.50"))
        let library = TemplateLibrary(file: file)
        try library.save(template)
        template.items[0].amount = "4.50"
        try library.save(template)

        let reopened = TemplateLibrary(file: file)
        let copy = try #require(reopened.templates.first)
        #expect(reopened.templates.count == 1)
        #expect(copy == template)
        #expect(try LayoutRenderer.render(copy).rows == LayoutRenderer.render(template).rows)
    }

    @Test func savingAsNewRestoresTheOriginalAndKeepsOtherDrafts() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "templates.json")
        let library = TemplateLibrary(file: file)
        let original = LayoutTemplate.starter(.note)
        try library.save(original)
        let other = try #require(library.starters.first { $0.kind == .news })
        library[draft: other].body = "Work in progress"
        library[draft: original].name = "Copy"
        library[draft: original].body = "Second version"
        #expect(library.editedIDs == [original.id, other.id])

        let copiedID = try library.save(library[draft: original], asCopy: true)
        #expect(copiedID != original.id)
        #expect(library[draft: original] == original)
        #expect(library.editedIDs == [other.id])
        #expect(library[draft: other].body == "Work in progress")
        let reopened = TemplateLibrary(file: file)
        #expect(reopened.templates.first == original)
        #expect(reopened.templates.last?.id == copiedID)
        #expect(reopened.templates.last?.body == "Second version")
        library[draft: other] = other
        #expect(library.editedIDs.isEmpty)
    }

    @Test func invoicePresetsKeepSeparateDraftsWhenSavedAsCopies() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = TemplateLibrary(file: directory.appending(path: "templates.json"))
        let invoices = library.starters.filter { $0.kind == .invoice }
        let sales = try #require(invoices.first { $0.name == "Sales Invoice" })
        let service = try #require(invoices.first { $0.name == "Service Invoice" })
        library[draft: sales].body = "Sales draft"
        library[draft: service].body = "Service draft"

        let savedID = try library.save(library[draft: sales], asCopy: true)
        #expect(savedID != sales.id)
        #expect(library.templates.first?.body == "Sales draft")
        #expect(library[draft: sales] == sales)
        #expect(library[draft: service].body == "Service draft")
        #expect(library.editedIDs == [service.id])
    }

    @Test func unsupportedArchiveIsPreservedOnSave() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        let archive = Data(#"{"version":2,"templates":[]}"#.utf8)
        try archive.write(to: file)
        let library = TemplateLibrary(file: file)

        #expect(library.loadIssue != nil)
        let original = try #require(library.starters.first)
        library[draft: original].body = "Keep this draft"
        #expect(throws: (any Error).self) { try library.save(library[draft: original], asCopy: true) }
        #expect(library[draft: original].body == "Keep this draft")
        #expect(try Data(contentsOf: file) == archive)
    }
}
