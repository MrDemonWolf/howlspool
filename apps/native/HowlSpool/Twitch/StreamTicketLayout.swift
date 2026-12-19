//
//  StreamTicketLayout.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation

enum StreamTicketLayout {
    enum Style: String, CaseIterable, Codable, Identifiable, Sendable {
        case classic, compact, headline

        var id: Self { self }
        var title: String {
            switch self {
            case .classic: "Classic"
            case .compact: "Compact"
            case .headline: "Headline"
            }
        }
    }

    static let maximumRows = 320 - PrinterProtocol.tearRows

    static func render(heading: String, body: String, layout: Style = .classic, style: LayoutTemplate? = nil) throws -> LayoutRaster {
        var title = LayoutFont(postScriptName: "Helvetica-Bold", size: 32, alignment: .center)
        var copy = LayoutFont(size: 22)
        switch layout {
        case .classic: break
        case .compact:
            title.size = 25
            title.alignment = .leading
            copy.size = 18
        case .headline:
            title.postScriptName = "Georgia-Bold"
            title.size = 34
            copy.postScriptName = "Georgia"
            copy.size = 20
        }
        var ticket = LayoutTemplate.starter(.custom)
        var artwork: LayoutArtwork?
        if let style {
            // Copy presentation only. Ticket text always comes from the approved event.
            title.postScriptName = style.titleFont.postScriptName
            copy.postScriptName = style.bodyFont.postScriptName
            ticket.horizontalPadding = style.horizontalPadding
            ticket.verticalPadding = style.verticalPadding
            ticket.darkness = style.darkness
            artwork = style.printableArtwork
            artwork?.size = .small
        }
        var blocks = [LayoutBlock(kind: .text, text: heading, font: title)]
        if let artwork { blocks.append(LayoutBlock(kind: .image, artwork: artwork)) }
        if layout != .compact { blocks.append(LayoutBlock(kind: .divider)) }
        blocks.append(LayoutBlock(kind: .text, text: body, font: copy))
        ticket.blocks = blocks
        let raster = try LayoutRenderer.render(ticket)
        guard raster.height <= maximumRows else {
            throw TicketError.tooTall
        }
        return raster
    }

    private enum TicketError: LocalizedError {
        case tooTall

        var errorDescription: String? {
            "This ticket exceeds the 320-dot limit including feed. Try Compact, shorten the text or reduce the saved padding."
        }
    }
}
