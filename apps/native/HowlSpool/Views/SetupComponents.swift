//
//  SetupComponents.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

struct SetupCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.10), lineWidth: 1).allowsHitTesting(false) }
    }
}

struct SetupHeader: View {
    let title: String
    let subtitle: String
    let systemImage: String
    @ScaledMetric(relativeTo: .title2) private var titleSize = 22.0

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(.title3, weight: .semibold))
                .foregroundStyle(Color(red: 15/255, green: 172/255, blue: 237/255))
                .frame(width: 40, height: 40)
                .background(Color(red: 9/255, green: 21/255, blue: 51/255), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: titleSize, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct SetupStatus: View {
    enum Tone {
        case neutral, info, success
    }

    let title: String
    let systemImage: String
    var tone: Tone = .neutral
    @Environment(\.colorScheme) private var appearance

    private var accent: Color {
        switch tone {
        case .neutral: .secondary
        case .info: appearance == .dark ? Color(red: 0.41, green: 0.75, blue: 1) : Color(red: 0.05, green: 0.34, blue: 0.67)
        case .success: appearance == .dark ? Color(red: 0.28, green: 0.86, blue: 0.53) : Color(red: 0.09, green: 0.46, blue: 0.25)
        }
    }

    var body: some View {
        SetupActionLabel(title: title, alternatives: [], systemImage: systemImage)
            .foregroundStyle(accent)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(accent.opacity(0.12), in: Capsule())
            .font(.callout.weight(.semibold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
    }
}

/// Retain the width of the longest state label without displaying it or exposing it to VoiceOver.
struct SetupActionLabel: View {
    let title: String
    let alternatives: [String]
    let systemImage: String
    @ScaledMetric(relativeTo: .callout) private var symbolSize = 16.0

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .frame(width: symbolSize, height: symbolSize)
                .accessibilityHidden(true)
            ZStack {
                ForEach(alternatives, id: \.self) { alternative in
                    Text(alternative)
                        .hidden()
                        .accessibilityHidden(true)
                }
                Text(title)
            }
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(title)
    }
}
