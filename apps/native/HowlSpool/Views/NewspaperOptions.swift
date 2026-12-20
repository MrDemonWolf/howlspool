//
//  NewspaperOptions.swift
//  HowlSpool
//
//  Created by Nathanial Henniges on 2026-12-19.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

struct NewspaperOptions: View {
    @Binding var style: NewsStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Newspaper style").font(.callout.weight(.medium))
            Picker("Newspaper style", selection: $style) {
                ForEach(NewsStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(style.summary)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
                .help(style.summary)
        }
    }
}
