//
//  LayoutTemplate.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation

struct LayoutFont: Codable, Equatable, Sendable {
    enum Alignment: String, Codable, CaseIterable, Identifiable, Sendable {
        case leading, center, trailing

        var id: Self { self }
        var title: String {
            switch self {
            case .leading: "Left"
            case .center: "Center"
            case .trailing: "Right"
            }
        }
    }

    var postScriptName = "Helvetica"
    var size = 26
    var lineSpacing = 4
    var alignment: Alignment = .leading
}

struct LayoutItem: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var amount: String
}

struct LayoutDetails: Codable, Equatable, Sendable {
    var reference = ""
    var secondary = ""
    var date = ""
    var followUp = ""
}

struct LayoutArtwork: Codable, Equatable, Sendable {
    enum Placement: String, Codable, CaseIterable, Identifiable, Sendable {
        case beforeHeading, afterHeading, atEnd

        var id: Self { self }
        var title: String {
            switch self {
            case .beforeHeading: "Before heading"
            case .afterHeading: "After heading"
            case .atEnd: "End of strip"
            }
        }
    }

    enum Size: Int, Codable, CaseIterable, Identifiable, Sendable {
        case small = 96, medium = 176, full = 352

        var id: Self { self }
        var title: String { "\(rawValue) dots" }
    }

    var name: String
    var png: Data
    var placement: Placement = .afterHeading
    var size: Size = .small
    var mode: LayoutTemplate.PhotoMode = .crisp
}

struct LayoutBlock: Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case text, divider, image
        var id: Self { self }
        var title: String { rawValue.capitalized }
    }

    static let limit = 12
    var id = UUID()
    var kind: Kind
    var text = ""
    var font = LayoutFont()
    var artwork: LayoutArtwork?
}

struct LayoutTemplate: Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case note, receipt, photo, research, news, invoice, custom

        // Keep older saved research cards editable without offering new ones.
        static let basicStarters: [Self] = [.note, .receipt, .photo]
        static let moreStarters: [Self] = [.news, .invoice, .custom]
        static let starters = basicStarters + moreStarters

        var id: Self { self }
        var title: String {
            switch self {
            case .note: "Note"
            case .receipt: "Itemized receipt"
            case .photo: "Photo with caption"
            case .research: "Research card"
            case .news: "News brief"
            case .invoice: "Mini invoice"
            case .custom: "Custom layout"
            }
        }

        var usesLineItems: Bool { self == .receipt || self == .invoice }
    }

    enum PhotoMode: String, Codable, CaseIterable, Identifiable, Sendable {
        case crisp, dithered

        var id: Self { self }
        var title: String {
            switch self {
            case .crisp: "High contrast"
            case .dithered: "Dithered"
            }
        }
    }

    enum Darkness: String, Codable, CaseIterable, Identifiable, Sendable {
        case lighter, normal, darker

        var id: Self { self }
        var title: String { rawValue.capitalized }
    }

    static let paddingRange = 0...48
    static let currencies = ["USD", "EUR", "GBP", "CAD", "AUD", "JPY", "KWD"]

    var id = UUID()
    var kind: Kind
    var name: String
    var title: String
    var body = ""
    var titleFont = LayoutFont(postScriptName: "Helvetica-Bold", size: 38, alignment: .center)
    var bodyFont = LayoutFont()
    var items: [LayoutItem] = []
    var currencyCode = "USD"
    var photo: Data?
    var photoMode: PhotoMode = .dithered
    var details: LayoutDetails?
    var newsStyle: NewsStyle?
    var artwork: LayoutArtwork?
    var blocks: [LayoutBlock]?

    // Missing options in a saved layout retain the original raster settings.
    private var sidePadding: Int?
    private var endPadding: Int?
    private var tone: Darkness?

    var horizontalPadding: Int {
        get { Self.clampPadding(sidePadding ?? 16) }
        set { sidePadding = newValue == 16 ? nil : Self.clampPadding(newValue) }
    }

    var verticalPadding: Int {
        get { Self.clampPadding(endPadding ?? 14) }
        set { endPadding = newValue == 14 ? nil : Self.clampPadding(newValue) }
    }

    var darkness: Darkness {
        get { tone ?? .normal }
        set { tone = newValue == .normal ? nil : newValue }
    }

    private static func clampPadding(_ value: Int) -> Int {
        min(paddingRange.upperBound, max(paddingRange.lowerBound, value))
    }

    var printableArtwork: LayoutArtwork? {
        artwork ?? photo.map { LayoutArtwork(name: "Photo", png: $0, size: .full, mode: photoMode) }
    }

    static func starter(_ kind: Kind) -> Self {
        switch kind {
        case .note:
            Self(kind: kind, name: kind.title, title: "Quick note", body: "Write your note here.")
        case .receipt:
            Self(kind: kind, name: kind.title, title: "Receipt", items: [
                LayoutItem(name: "Coffee", amount: "3.50"),
                LayoutItem(name: "Muffin", amount: "4.25"),
            ])
        case .photo:
            Self(kind: kind, name: kind.title, title: "Photo", body: "Add a caption.")
        case .research:
            Self(kind: kind, name: kind.title, title: "Paper test",
                 body: "Bold type stayed clear on plain stock.",
                 titleFont: LayoutFont(postScriptName: "Helvetica-Bold", size: 34),
                 bodyFont: LayoutFont(size: 20),
                 details: LayoutDetails(reference: "Bench notes, p. 12", secondary: "One test strip",
                                        date: "19 Dec 2026", followUp: "Compare serif and mono."))
        case .news:
            Self(kind: kind, name: kind.title, title: "First print rolls out",
                 body: "A pocket printer turned a line of type into paper. The next trial will compare three typefaces.",
                 titleFont: LayoutFont(postScriptName: "Georgia-Bold", size: 35),
                 bodyFont: LayoutFont(postScriptName: "Georgia", size: 21),
                 details: LayoutDetails(reference: "THE HOWL", secondary: "Workshop desk", date: "19 Dec 2026"))
        case .invoice:
            Self(kind: kind, name: kind.title, title: "Invoice", body: "Due on receipt.",
                 titleFont: LayoutFont(postScriptName: "Helvetica-Bold", size: 32, alignment: .center),
                 bodyFont: LayoutFont(size: 22),
                 items: [LayoutItem(name: "Layout design", amount: "42.00"),
                         LayoutItem(name: "Proof strip", amount: "8.50")],
                 details: LayoutDetails(reference: "042", secondary: "Studio North",
                                        date: "19 Dec 2026", followUp: "Pine Press"))
        case .custom:
            Self(kind: kind, name: kind.title, title: "",
                 blocks: [
                    LayoutBlock(kind: .text, text: "Custom strip",
                                font: LayoutFont(postScriptName: "Helvetica-Bold", size: 36, alignment: .center)),
                    LayoutBlock(kind: .divider),
                    LayoutBlock(kind: .text, text: "Add or rearrange blocks to make your own layout."),
                 ])
        }
    }
}

extension LayoutTemplate {
    /// The original starter comes first. Every call creates independently editable copies.
    static func presets(_ kind: Kind) -> [LayoutTemplate] {
        switch kind {
        case .note:
            [
                .starter(kind),
                Self(kind: kind, name: "Packing List", title: "Market day",
                     body: "[ ] Tablecloth\n[ ] Card reader\n[ ] Paper rolls\n[ ] Price tags\n[ ] Tote bags",
                     titleFont: LayoutFont(postScriptName: "Helvetica-Bold", size: 34),
                     bodyFont: LayoutFont(postScriptName: "Courier", size: 26, lineSpacing: 10)),
                Self(kind: kind, name: "Thank You Note", title: "Thank you!",
                     body: "Your order made our day.\n\nWith love,\nThe Pine Press team",
                     titleFont: LayoutFont(postScriptName: "Georgia-Bold", size: 40, alignment: .center),
                     bodyFont: LayoutFont(postScriptName: "Georgia-Italic", size: 24, alignment: .center))
            ]
        case .receipt:
            [
                .starter(kind),
                Self(kind: kind, name: "Market Receipt", title: "Maple Market",
                     body: "Open Saturdays, 8 AM to 1 PM",
                     titleFont: LayoutFont(postScriptName: "Georgia-Bold", size: 32, alignment: .center),
                     bodyFont: LayoutFont(postScriptName: "Courier", size: 20),
                     items: [LayoutItem(name: "Honeycrisp apples", amount: "4.50"),
                             LayoutItem(name: "Sourdough loaf", amount: "6.00"),
                             LayoutItem(name: "Clover honey", amount: "8.75")]),
                Self(kind: kind, name: "Merch Receipt", title: "NIGHT OWL MERCH",
                     body: "Thanks for coming to the show!",
                     titleFont: LayoutFont(postScriptName: "Helvetica-Bold", size: 32),
                     bodyFont: LayoutFont(size: 23),
                     items: [LayoutItem(name: "Tour tee / M", amount: "25.00"),
                             LayoutItem(name: "Poster", amount: "12.00"),
                             LayoutItem(name: "Sticker pack", amount: "5.00")])
            ]
        case .photo:
            [
                .starter(kind),
                Self(kind: kind, name: "Travel Postcard", title: "Lake Superior",
                     body: "A foggy morning in Duluth.\nAugust 2026",
                     titleFont: LayoutFont(postScriptName: "Georgia-Bold", size: 34, alignment: .center),
                     bodyFont: LayoutFont(postScriptName: "Georgia-Italic", size: 21, alignment: .center)),
                Self(kind: kind, name: "Product Tag", title: "Stoneware Mug",
                     body: "Midnight glaze / 12 oz\nBatch 07        $28.00",
                     titleFont: LayoutFont(postScriptName: "Helvetica-Bold", size: 32),
                     bodyFont: LayoutFont(postScriptName: "Courier", size: 23))
            ]
        case .research:
            []
        case .news:
            [
                .starter(kind),
                Self(kind: kind, name: "Sunday Front Page", title: "Pier lights return",
                     body: "After a month of repairs, the pier reopened at dusk. Families lined the rail for the first ferry.",
                     titleFont: LayoutFont(postScriptName: "Georgia-Bold", size: 34, alignment: .center),
                     bodyFont: LayoutFont(postScriptName: "Georgia", size: 20),
                     details: LayoutDetails(reference: "HARBOR POST", secondary: "Mira Lane",
                                            date: "Sunday, 20 Dec 2026", followUp: "Volunteers relit 42 lamps."),
                     newsStyle: .frontPage),
                Self(kind: kind, name: "Community Bulletin", title: "Market moves inside",
                     body: "Find the winter market in the old fire hall. Use the Oak Street entrance.",
                     titleFont: LayoutFont(postScriptName: "Helvetica-Bold", size: 30),
                     bodyFont: LayoutFont(size: 21),
                     details: LayoutDetails(reference: "TOWN BULLETIN", secondary: "Market team",
                                            date: "20 Dec 2026  /  Issue 09", followUp: "Saturday, 9 AM to 1 PM"),
                     newsStyle: .bulletin)
            ]
        case .invoice:
            [
                .starter(kind),
                Self(kind: kind, name: "Sales Invoice", title: "Sales Invoice", body: "Due 3 Jan 2027.",
                     titleFont: LayoutFont(postScriptName: "Georgia-Bold", size: 30, alignment: .center),
                     bodyFont: LayoutFont(size: 21),
                     items: [LayoutItem(name: "Art print set", amount: "24.00"),
                             LayoutItem(name: "Enamel pin", amount: "8.00"),
                             LayoutItem(name: "Sticker sheet", amount: "4.50")],
                     details: LayoutDetails(reference: "S-104", secondary: "North Shore Press",
                                            date: "20 Dec 2026", followUp: "River Books")),
                Self(kind: kind, name: "Service Invoice", title: "Service Invoice", body: "Due within 30 days.",
                     titleFont: LayoutFont(postScriptName: "Helvetica-Bold", size: 31),
                     bodyFont: LayoutFont(postScriptName: "Courier", size: 20),
                     items: [LayoutItem(name: "Logo sketch", amount: "90.00"),
                             LayoutItem(name: "Print setup", amount: "35.00"),
                             LayoutItem(name: "Final proofs", amount: "20.00")],
                     details: LayoutDetails(reference: "D-078", secondary: "Cedar Studio",
                                            date: "20 Dec 2026", followUp: "Harbor Coffee"))
            ]
        case .custom:
            [
                .starter(kind),
                Self(kind: kind, name: "Pickup Ticket", title: "", blocks: [
                    LayoutBlock(kind: .text, text: "PICKUP",
                                font: LayoutFont(postScriptName: "Helvetica-Bold", size: 20, alignment: .center)),
                    LayoutBlock(kind: .text, text: "A17",
                                font: LayoutFont(postScriptName: "Helvetica-Bold", size: 62, alignment: .center)),
                    LayoutBlock(kind: .divider),
                    LayoutBlock(kind: .text, text: "1  Oat latte\n2  Cinnamon buns",
                                font: LayoutFont(postScriptName: "Courier", size: 26)),
                    LayoutBlock(kind: .divider),
                    LayoutBlock(kind: .text, text: "Sam  /  10:15 AM",
                                font: LayoutFont(size: 24, alignment: .trailing))
                ]),
                Self(kind: kind, name: "Stream Rundown", title: "", blocks: [
                    LayoutBlock(kind: .text, text: "Tonight’s stream",
                                font: LayoutFont(postScriptName: "Georgia-Bold", size: 33)),
                    LayoutBlock(kind: .text, text: "SATURDAY / CENTRAL TIME",
                                font: LayoutFont(postScriptName: "Helvetica-Bold", size: 18)),
                    LayoutBlock(kind: .divider),
                    LayoutBlock(kind: .text, text: "7:00 PM   Welcome\n7:10 PM   Community game\n8:30 PM   Q&A\n8:50 PM   Raid",
                                font: LayoutFont(postScriptName: "Courier", size: 22, lineSpacing: 8))
                ])
            ]
        }
    }
}

struct LayoutFontChoice: Identifiable, Sendable {
    let id: String
    let title: String
}
