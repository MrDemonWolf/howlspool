//
//  LayoutRenderer.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct LayoutRaster: Sendable {
    let image: CGImage
    let rows: [Data]
    let warnings: [String]
    let transcript: String

    var width: Int { image.width }
    var height: Int { rows.count }
}

enum LayoutError: LocalizedError, Equatable {
    case blank, tooLong, tooWide, fontSize, invalidPhoto, invalidCurrency, renderFailed
    case missingArtwork(Int), blankArtwork(String)
    case invalidItem(Int)

    var errorDescription: String? {
        switch self {
        case .blank: "Add text or a photo with visible detail."
        case .tooLong: "This layout exceeds the 448-dot print limit. Shorten the text or reduce padding or type size."
        case .tooWide: "Text or an amount is wider than its column. Reduce side padding or type size."
        case .fontSize: "Choose a font size from 12 to 72 dots and line spacing from 0 to 20 dots."
        case .missingArtwork(let block): "Choose artwork for block \(block) or remove the image block."
        case .blankArtwork(let name): "“\(name)” would print blank. Change the print style or choose a darker image."
        case .invalidPhoto: "Choose a readable JPEG, PNG, or HEIC photo under 20 MB and 25 megapixels."
        case .invalidCurrency: "Choose one of the supported receipt currencies."
        case .invalidItem(let row): "Enter a name and nonnegative amount for item \(row). Use a decimal point and the chosen currency’s precision."
        case .renderFailed: "HowlSpool could not create the print image."
        }
    }
}

enum LayoutRenderer {
    static let width = 384
    static let maximumRows = 448
    private static let maximumPhotoWidth = LayoutArtwork.Size.full.rawValue

    static func installedFonts() -> [LayoutFontChoice] {
        let names = CTFontManagerCopyAvailablePostScriptNames() as? [String] ?? []
        return names.map { name in
            let font = CTFontCreateWithName(name as CFString, 26, nil)
            return LayoutFontChoice(id: name, title: CTFontCopyDisplayName(font) as String)
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    static func render(_ template: LayoutTemplate) throws -> LayoutRaster {
        var page = try LayoutPage(template)
        if template.kind == .custom {
            let blocks = template.blocks ?? []
            guard blocks.count <= LayoutBlock.limit else { throw LayoutError.tooLong }
            for (index, block) in blocks.enumerated() {
                try Task.checkCancellation()
                switch block.kind {
                case .text: try page.addText(block.text, style: block.font, fallback: "Helvetica")
                case .divider: try page.addRule()
                case .image:
                    guard let artwork = block.artwork else { throw LayoutError.missingArtwork(index + 1) }
                    try page.addPhoto(artwork)
                }
            }
            return try page.finish()
        }
        let artwork = template.printableArtwork
        let details = template.details ?? LayoutDetails()
        let newsStyle = template.newsStyle ?? .classic
        if let artwork, artwork.placement == .beforeHeading { try page.addPhoto(artwork) }
        if template.kind == .news {
            try page.addNewsHeader(details, style: newsStyle)
        }
        try page.addText(template.title, style: template.titleFont, fallback: "Helvetica-Bold")
        if let artwork, artwork.placement == .afterHeading { try page.addPhoto(artwork) }
        switch template.kind {
        case .note:
            if page.hasContent && !template.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try page.addRule()
            }
            try page.addText(template.body, style: template.bodyFont, fallback: "Helvetica")
        case .receipt:
            try page.addReceipt(template)
            try page.addText(template.body, style: template.bodyFont, fallback: "Helvetica")
        case .photo:
            try page.addText(template.body, style: template.bodyFont, fallback: "Helvetica")
        case .research:
            try page.addMetadata("Source", value: details.reference)
            try page.addMetadata("Recorded", value: details.date)
            if page.hasContent { try page.addRule() }
            try page.addSection("Finding", text: template.body, style: template.bodyFont)
            try page.addSection("Evidence", text: details.secondary, style: template.bodyFont)
            try page.addSection("Next step", text: details.followUp, style: template.bodyFont)
        case .news:
            var deckStyle = template.bodyFont
            guard (12...72).contains(deckStyle.size) else { throw LayoutError.fontSize }
            deckStyle.size = min(72, deckStyle.size + 2)
            try page.addText(details.followUp, style: deckStyle, fallback: "Georgia")
            try page.addMetadata("By", value: details.secondary)
            try page.addText(template.body, style: template.bodyFont, fallback: "Georgia")
            if newsStyle.hasClosingRule && page.hasContent {
                try page.addRule(weight: newsStyle.ruleWeight)
            }
        case .invoice:
            try page.addMetadata("Number", value: details.reference)
            try page.addMetadata("Issued", value: details.date)
            try page.addMetadata("From", value: details.secondary)
            try page.addMetadata("To", value: details.followUp)
            try page.addReceipt(template)
            try page.addText(template.body, style: template.bodyFont, fallback: "Helvetica")
        case .custom:
            break
        }
        if let artwork, artwork.placement == .atEnd { try page.addPhoto(artwork) }
        return try page.finish()
    }

    static func testPrint() throws -> LayoutRaster {
        var page = try LayoutPage()
        let context = page.context
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 46, nil)
        guard CTFontCopyPostScriptName(font) as String == "Helvetica-Bold" else { throw LayoutError.renderFailed }
        let line = CTLineCreateWithAttributedString(attributed("Hello World", font: font))
        let bounds = CTLineGetImageBounds(line, context)
        context.textPosition = CGPoint(
            x: (192 - bounds.midX).rounded(),
            y: (32 - bounds.midY).rounded() + CGFloat(maximumRows - 64)
        )
        CTLineDraw(line, context)
        page.transcript = ["Hello World"]
        return try page.finish(height: 64)
    }

    fileprivate static func attributed(_ text: String, font: CTFont) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ])
    }

    static func importPhoto(_ url: URL) throws -> Data {
        let maximumFileSize = 20 * 1024 * 1024
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard url.isFileURL,
              let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true, let size = values.fileSize, size <= maximumFileSize,
              let handle = try? FileHandle(forReadingFrom: url) else { throw LayoutError.invalidPhoto }
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount: maximumFileSize + 1), data.count <= maximumFileSize,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let type = CGImageSourceGetType(source) as String?,
              [UTType.jpeg.identifier, UTType.png.identifier, UTType.heic.identifier].contains(type),
              CGImageSourceGetCount(source) == 1,
              let (width, height) = photoSize(source), width <= 25_000_000 / height else {
            throw LayoutError.invalidPhoto
        }
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPhotoWidth,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary) else { throw LayoutError.invalidPhoto }
        let fit = min(1, CGFloat(maximumPhotoWidth) / CGFloat(thumbnail.width),
                      CGFloat(LayoutPage.maximumPhotoHeight) / CGFloat(thumbnail.height))
        let outputWidth = max(1, Int((CGFloat(thumbnail.width) * fit).rounded(.down)))
        let outputHeight = max(1, Int((CGFloat(thumbnail.height) * fit).rounded(.down)))
        let context = try LayoutPage.grayContext(width: outputWidth, height: outputHeight)
        context.interpolationQuality = .high
        context.draw(thumbnail, in: CGRect(x: 0, y: 0, width: outputWidth, height: outputHeight))
        let dataOut = NSMutableData()
        guard let gray = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(dataOut, UTType.png.identifier as CFString, 1, nil)
        else { throw LayoutError.renderFailed }
        CGImageDestinationAddImage(destination, gray, nil)
        guard CGImageDestinationFinalize(destination) else { throw LayoutError.renderFailed }
        return dataOut as Data
    }

    private static func photoSize(_ source: CGImageSource) -> (Int, Int)? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, width > 0,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, height > 0 else { return nil }
        return (width, height)
    }

    static func decodeSavedPhoto(_ data: Data) throws -> CGImage {
        guard data.count <= 256 * 1024,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              CGImageSourceGetCount(source) == 1,
              let (width, height) = photoSize(source), width <= maximumPhotoWidth, height <= LayoutPage.maximumPhotoHeight,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw LayoutError.invalidPhoto }
        return image
    }
}

private struct LayoutPage {
    static let maximumPhotoHeight = 256

    let context: CGContext
    private let margin: Int
    private let padding: Int
    private let darkness: LayoutTemplate.Darkness
    private var cursor: Int
    private var contentWidth: Int { LayoutRenderer.width - 2 * margin }
    var hasContent: Bool { cursor > padding }
    var transcript: [String] = []
    private var warnings: Set<String> = []
    private var ditherAreas: [CGRect] = []
    private var photoPixels: [(name: String, range: Range<Int>)] = []

    init(_ template: LayoutTemplate? = nil) throws {
        margin = template?.horizontalPadding ?? 0
        padding = template?.verticalPadding ?? 0
        darkness = template?.darkness ?? .normal
        cursor = padding
        context = try Self.grayContext(width: LayoutRenderer.width, height: LayoutRenderer.maximumRows)
    }

    static func grayContext(width: Int, height: Int) throws -> CGContext {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { throw LayoutError.renderFailed }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: 0, alpha: 1)
        return context
    }

    private struct Line {
        let text: CTLine
        let x: CGFloat
        let baseline: CGFloat
    }

    private struct Block {
        var lines: [Line] = []
        var height = 0
    }

    private mutating func measure(_ raw: String, style: LayoutFont, fallback: String, width: Int) throws -> Block {
        guard raw.utf8.count <= 8192 else { throw LayoutError.tooLong }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return Block() }
        guard (12...72).contains(style.size), (0...20).contains(style.lineSpacing) else {
            throw LayoutError.fontSize
        }
        let font = font(style, fallback: fallback)
        let fontName = CTFontCopyPostScriptName(font) as String
        let attributed = LayoutRenderer.attributed(text, font: font)
        let typesetter = CTTypesetterCreateWithAttributedString(attributed)
        var block = Block()
        var offset = 0
        while offset < attributed.length {
            try Task.checkCancellation()
            let fitting = CTTypesetterSuggestLineBreak(typesetter, offset, Double(width - 4))
            guard fitting > 0 else { throw LayoutError.tooWide }
            let line = CTTypesetterCreateLine(typesetter, CFRange(location: offset, length: fitting))
            offset += fitting
            checkGlyphs(line, fontName: fontName)
            let metrics = measure(line)
            guard metrics.width <= CGFloat(width) else { throw LayoutError.tooWide }
            guard block.height + metrics.height <= LayoutRenderer.maximumRows else { throw LayoutError.tooLong }
            let spare = CGFloat(width) - metrics.width
            let alignmentOffset: CGFloat = switch style.alignment {
            case .leading: 0
            case .center: (spare / 2).rounded(.down)
            case .trailing: spare
            }
            block.lines.append(Line(text: line, x: alignmentOffset - metrics.left,
                                    baseline: CGFloat(block.height) + metrics.ascent))
            block.height += metrics.height
            if offset < attributed.length { block.height += style.lineSpacing }
        }
        return block
    }

    private mutating func font(_ style: LayoutFont, fallback: String) -> CTFont {
        let face = CTFontCreateWithName(style.postScriptName as CFString, CGFloat(style.size), nil)
        guard CTFontCopyPostScriptName(face) as String == style.postScriptName else {
            warnings.insert("Font \(style.postScriptName) is unavailable. Preview uses \(fallback).")
            return CTFontCreateWithName(fallback as CFString, CGFloat(style.size), nil)
        }
        return face
    }

    private mutating func checkGlyphs(_ line: CTLine, fontName: String) {
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            if let actual = (CTRunGetAttributes(run) as? [String: Any])?[kCTFontAttributeName as String] {
                let face = actual as! CTFont
                if CTFontCopyPostScriptName(face) as String != fontName {
                    warnings.insert("Some characters use a fallback font. Check the preview.")
                }
            }
            var glyphs = [CGGlyph](repeating: 0, count: CTRunGetGlyphCount(run))
            if !glyphs.isEmpty {
                CTRunGetGlyphs(run, CFRange(), &glyphs)
                if glyphs.contains(0) { warnings.insert("Some characters have no glyph. Check the preview.") }
            }
        }
    }

    private func measure(_ line: CTLine) -> (left: CGFloat, width: CGFloat, height: Int, ascent: CGFloat) {
        context.textPosition = .zero
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        let advance = CTLineGetTypographicBounds(line, &ascent, &descent, nil) - CTLineGetTrailingWhitespaceWidth(line)
        let ink = CTLineGetImageBounds(line, context)
        let left = ink.isNull ? 0 : floor(min(0, ink.minX))
        let right = ceil(ink.isNull ? advance : max(advance, ink.maxX))
        let top = ceil(ink.isNull ? ascent : max(ascent, ink.maxY))
        let bottom = ceil(ink.isNull ? descent : max(descent, -ink.minY))
        return (left, right - left, max(1, Int(top + bottom)), top)
    }

    private func draw(_ block: Block, x: Int, top: Int) {
        for line in block.lines {
            context.textPosition = CGPoint(x: CGFloat(x) + line.x,
                                           y: CGFloat(LayoutRenderer.maximumRows - top) - line.baseline)
            CTLineDraw(line.text, context)
        }
    }

    private mutating func reserve(_ height: Int, gap: Int) throws -> Int {
        guard cursor + height + gap + padding <= LayoutRenderer.maximumRows else { throw LayoutError.tooLong }
        let top = cursor
        cursor += height + gap
        return top
    }

    mutating func addText(_ text: String, style: LayoutFont, fallback: String) throws {
        let block = try measure(text, style: style, fallback: fallback, width: contentWidth)
        guard !block.lines.isEmpty else { return }
        let top = try reserve(block.height, gap: 5)
        draw(block, x: margin, top: top)
        transcript.append(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    mutating func addMetadata(_ label: String, value: String) throws {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        try addText("\(label): \(text)", style: LayoutFont(size: 18, lineSpacing: 2), fallback: "Helvetica")
    }

    mutating func addSection(_ label: String, text: String, style: LayoutFont) throws {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        try addText(label, style: LayoutFont(postScriptName: "Helvetica-Bold", size: 17), fallback: "Helvetica-Bold")
        try addText(text, style: style, fallback: "Helvetica")
    }

    mutating func addNewsHeader(_ details: LayoutDetails, style: NewsStyle) throws {
        guard !details.reference.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !details.date.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        try addText(details.reference, style: style.mastheadFont, fallback: "Helvetica-Bold")
        try addText(details.date, style: style.dateFont, fallback: "Helvetica")
        try addRule(weight: style.ruleWeight, gap: style.headlineGap)
    }

    mutating func addRule(weight: Int = 2, gap: Int = 7) throws {
        let top = try reserve(weight, gap: gap)
        context.fill(CGRect(x: margin, y: LayoutRenderer.maximumRows - top - weight, width: contentWidth, height: weight))
    }

    mutating func addPhoto(_ artwork: LayoutArtwork) throws {
        let image = try LayoutRenderer.decodeSavedPhoto(artwork.png)
        let width = min(artwork.size.rawValue, image.width, contentWidth)
        let height = max(1, image.height * width / image.width)
        let top = try reserve(height, gap: 7)
        let left = (LayoutRenderer.width - width) / 2
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: left, y: LayoutRenderer.maximumRows - top - height,
                                       width: width, height: height))
        if artwork.mode == .dithered {
            ditherAreas.append(CGRect(x: left, y: top, width: width, height: height))
        }
        // Each photo owns its entire strip of rows, including the white side margins.
        photoPixels.append((artwork.name, (top * LayoutRenderer.width)..<((top + height) * LayoutRenderer.width)))
        transcript.append("Image: \(artwork.name)")
    }

    mutating func addReceipt(_ template: LayoutTemplate) throws {
        guard LayoutTemplate.currencies.contains(template.currencyCode) else { throw LayoutError.invalidCurrency }
        guard template.items.count <= 24 else { throw LayoutError.tooLong }
        let digits = switch template.currencyCode {
        case "JPY": 0
        case "KWD": 3
        default: 2
        }
        let unit = [1, 10, 100, 1000][digits]
        let amounts = try template.items.enumerated().map { index, item in
            guard !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let amount = Self.amount(item.amount, digits: digits, unit: unit) else {
                throw LayoutError.invalidItem(index + 1)
            }
            return amount
        }
        let total = amounts.reduce(0, +)
        let labels = template.items.map(\.name) + ["Total (\(template.currencyCode))"]
        let prices = (amounts + [total]).map { amount in
            guard digits > 0 else { return String(amount) }
            let fraction = String(amount % unit)
            return "\(amount / unit)." + String(repeating: "0", count: digits - fraction.count) + fraction
        }
        var priceStyle = template.bodyFont
        priceStyle.alignment = .trailing
        guard (12...72).contains(priceStyle.size) else { throw LayoutError.fontSize }
        let priceFace = font(priceStyle, fallback: "Helvetica")
        let priceWidth = 4 + (prices.map { price in
            let line = CTLineCreateWithAttributedString(LayoutRenderer.attributed(price, font: priceFace))
            return Int(measure(line).width)
        }.max() ?? 0)
        let labelWidth = contentWidth - priceWidth - 12
        guard labelWidth >= 90 else { throw LayoutError.tooWide }
        if hasContent { try addRule() }
        for (index, (label, price)) in zip(labels, prices).enumerated() {
            if index == labels.count - 1 && !amounts.isEmpty { try addRule() }
            let description = try measure(label, style: template.bodyFont, fallback: "Helvetica", width: labelWidth)
            let amount = try measure(price, style: priceStyle, fallback: "Helvetica", width: priceWidth)
            guard amount.lines.count == 1 else { throw LayoutError.tooWide }
            let top = try reserve(max(description.height, amount.height), gap: 4)
            draw(description, x: margin, top: top)
            draw(amount, x: margin + contentWidth - priceWidth, top: top)
            transcript.append("\(label): \(price)")
        }
    }

    private static func amount(_ text: String, digits: Int, unit: Int) -> Int? {
        let input = text.trimmingCharacters(in: .whitespaces)
        guard input.utf8.count <= 7 + 1 + digits else { return nil }
        let fields = input.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(fields.count), let whole = fields.first, (1...7).contains(whole.utf8.count),
              whole.utf8.allSatisfy({ (48...57).contains($0) }), let integer = Int(whole) else { return nil }
        if fields.count == 1 { return integer * unit }
        let decimals = fields[1]
        guard !decimals.isEmpty, decimals.utf8.count <= digits,
              decimals.utf8.allSatisfy({ (48...57).contains($0) }),
              let padded = Int(String(decimals) + String(repeating: "0", count: digits - decimals.utf8.count)) else {
            return nil
        }
        // Seven whole digits and at most 24 entries keep every amount and the total within Int.
        return integer * unit + padded
    }

    func finish(height requestedHeight: Int? = nil) throws -> LayoutRaster {
        guard requestedHeight != nil || hasContent else { throw LayoutError.blank }
        let height = requestedHeight ?? cursor + padding
        let width = LayoutRenderer.width
        guard (1...LayoutRenderer.maximumRows).contains(height), let data = context.data else {
            throw LayoutError.renderFailed
        }
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        let offset = switch darkness {
        case .lighter: -32
        case .normal: 0
        case .darker: 32
        }
        // Keep solid black and white intact at both ends of the dither matrix.
        let thresholds = [8, 136, 40, 168, 200, 72, 232, 104, 56, 184, 24, 152, 248, 120, 216, 88]
            .map { min(255, max(1, $0 + offset)) }
        var rows = [Data]()
        var preview = [UInt8](repeating: 255, count: width * height)
        var markCount = 0
        for y in 0..<height {
            var row = [UInt8](repeating: 0, count: width / 8)
            for x in 0..<width {
                let idx = y * width + x
                let threshold = ditherAreas.contains { $0.contains(CGPoint(x: x, y: y)) }
                    ? thresholds[(y % 4) * 4 + x % 4]
                    : 145 + offset
                if Int(pixels[idx]) < threshold {
                    row[x / 8] |= 1 << (x % 8)
                    preview[idx] = 0
                    markCount += 1
                }
            }
            rows.append(Data(row))
        }
        for photo in photoPixels where !preview[photo.range].contains(0) {
            throw LayoutError.blankArtwork(photo.name)
        }
        guard markCount > 0 else { throw LayoutError.blank }
        guard let provider = CGDataProvider(data: Data(preview) as CFData),
              let image = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ) else { throw LayoutError.renderFailed }
        return LayoutRaster(image: image, rows: rows, warnings: warnings.sorted(), transcript: transcript.joined(separator: "\n"))
    }
}
