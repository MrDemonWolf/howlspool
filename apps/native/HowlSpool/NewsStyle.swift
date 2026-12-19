//
//  NewsStyle.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

enum NewsStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case classic, frontPage, bulletin

    var id: Self { self }

    var title: String {
        switch self {
        case .classic: "Classic"
        case .frontPage: "Front Page"
        case .bulletin: "Bulletin"
        }
    }

    var summary: String {
        switch self {
        case .classic: "Centered masthead with a thin rule."
        case .frontPage: "Larger masthead with more space and a closing rule."
        case .bulletin: "Left-aligned masthead with a compact date and heavy rule."
        }
    }

    var mastheadFont: LayoutFont {
        switch self {
        case .classic: LayoutFont(postScriptName: "Georgia-Bold", size: 27, alignment: .center)
        case .frontPage: LayoutFont(postScriptName: "Georgia-Bold", size: 34, alignment: .center)
        case .bulletin: LayoutFont(postScriptName: "Helvetica-Bold", size: 22)
        }
    }

    var dateFont: LayoutFont {
        switch self {
        case .classic: LayoutFont(size: 18, alignment: .center)
        case .frontPage: LayoutFont(size: 16, alignment: .center)
        case .bulletin: LayoutFont(size: 16)
        }
    }

    var headlineGap: Int {
        switch self {
        case .classic: 7
        case .frontPage: 12
        case .bulletin: 5
        }
    }

    var ruleWeight: Int { self == .bulletin ? 4 : 2 }
    var hasClosingRule: Bool { self == .frontPage }
}
