//
//  BuiltInArtwork.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum BuiltInArtwork {
    static let images = [
        stamp("paw", name: "HowlSpool Paw", width: 144, height: 126) { context in
            context.translateBy(x: 15, y: 117)
            context.scaleBy(x: 0.40, y: -0.40)
            context.translateBy(x: -370, y: -467)
            for (x, y, tilt) in [(394.0, 591.0, -25.0), (464, 521, -9), (560, 521, 9), (630, 591, 25)] {
                context.saveGState()
                context.translateBy(x: x, y: y)
                context.rotate(by: tilt * .pi / 180)
                context.fillEllipse(in: CGRect(x: -35, y: -49, width: 70, height: 98))
                context.restoreGState()
            }
            let pad = CGMutablePath()
            pad.move(to: CGPoint(x: 512, y: 590))
            pad.addCurve(to: CGPoint(x: 430, y: 650), control1: CGPoint(x: 470, y: 590), control2: CGPoint(x: 459, y: 624))
            pad.addCurve(to: CGPoint(x: 413, y: 740), control1: CGPoint(x: 391, y: 684), control2: CGPoint(x: 386, y: 720))
            pad.addCurve(to: CGPoint(x: 512, y: 737), control1: CGPoint(x: 440, y: 760), control2: CGPoint(x: 475, y: 737))
            pad.addCurve(to: CGPoint(x: 611, y: 740), control1: CGPoint(x: 549, y: 737), control2: CGPoint(x: 584, y: 760))
            pad.addCurve(to: CGPoint(x: 594, y: 650), control1: CGPoint(x: 638, y: 720), control2: CGPoint(x: 633, y: 684))
            pad.addCurve(to: CGPoint(x: 512, y: 590), control1: CGPoint(x: 565, y: 624), control2: CGPoint(x: 554, y: 590))
            pad.closeSubpath()
            context.addPath(pad)
            context.fillPath()
        },
        stamp("dash", name: "Dashed Divider", width: 320, height: 24) { context in
            for x in stride(from: 7, through: 295, by: 24) {
                context.fill(CGRect(x: x, y: 10, width: 18, height: 4))
            }
        },
        stamp("star", name: "Star Stamp", width: 108, height: 108) { context in
            let star = CGMutablePath()
            for index in 0..<10 {
                let angle = CGFloat.pi / 2 + CGFloat(index) * .pi / 5
                let radius: CGFloat = index.isMultiple(of: 2) ? 43 : 20
                let point = CGPoint(x: 54 + cos(angle) * radius, y: 54 + sin(angle) * radius)
                if index == 0 { star.move(to: point) } else { star.addLine(to: point) }
            }
            star.closeSubpath()
            context.addPath(star)
            context.fillPath()
        }
    ].compactMap { $0 }

    private static func stamp(
        _ id: String,
        name: String,
        width: Int,
        height: Int,
        draw: (CGContext) -> Void
    ) -> PrintAsset? {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: 0, alpha: 1)
        draw(context)
        let png = NSMutableData()
        guard let image = context.makeImage(),
              let output = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output) else { return nil }
        return PrintAsset(id: id, name: name, png: png as Data)
    }
}
