//
//  font-proof.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

// Run with Swift on macOS. This draws one sample and has no printer or network access.
import CoreGraphics
import CoreText
import Foundation
import ImageIO

func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard CommandLine.arguments.count == 2 else {
    stop("Give one PostScript font name, for example Georgia-Bold.")
}
let name = CommandLine.arguments[1]
let font = CTFontCreateWithName(name as CFString, 46, nil)
guard CTFontCopyPostScriptName(font) as String == name else {
    stop("No exact font match. Use the PostScript name shown in Font Book.")
}

let text = "Hello World"
let characters = Array(text.utf16)
var glyphs = [CGGlyph](repeating: 0, count: characters.count)
guard CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count) else {
    stop("The font lacks a character in Hello World.")
}

let width = 384, height = 64
guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                              bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                              bitmapInfo: CGImageAlphaInfo.none.rawValue),
      let data = context.data else { stop("Could not allocate a sample strip.") }
context.setFillColor(gray: 1, alpha: 1)
context.fill(CGRect(x: 0, y: 0, width: width, height: height))
context.setFillColor(gray: 0, alpha: 1)
let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
    NSAttributedString.Key(kCTFontAttributeName as String): font,
    NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
]))
let bounds = CTLineGetImageBounds(line, context)
guard !bounds.isEmpty, bounds.width <= 352, bounds.height <= 56 else {
    stop("This face does not fit the sample at size 46 with the proposed margins.")
}
context.textPosition = CGPoint(x: (192 - bounds.midX).rounded(), y: (32 - bounds.midY).rounded())
CTLineDraw(line, context)

let pixels = data.assumingMemoryBound(to: UInt8.self)
var dots = 0
for i in 0..<(width * height) {
    pixels[i] = pixels[i] < 145 ? 0 : 255
    if pixels[i] == 0 {
        guard (16..<368).contains(i % width), (4..<60).contains(i / width) else {
            stop("A printed dot would cross the sample margin.")
        }
        dots += 1
    }
}
guard dots > 0 else { stop("This face produced a blank sample.") }

let output = FileManager.default.temporaryDirectory.appendingPathComponent("HowlSpool-\(UUID()).png")
guard let image = context.makeImage(),
      let file = CGImageDestinationCreateWithURL(output as CFURL, "public.png" as CFString, 1, nil)
else { stop("Could not create the sample image.") }
CGImageDestinationAddImage(file, image, nil)
guard CGImageDestinationFinalize(file) else { stop("Could not save the PNG.") }
print("\(name) · \(Int(bounds.width)) dots wide · \(dots) black dots")
print(output.path)
