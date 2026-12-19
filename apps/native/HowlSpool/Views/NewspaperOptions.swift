import SwiftUI

struct NewspaperOptions: View {
    @Binding var style: NewsStyle

    var body: some View {
        Picker("Newspaper style", selection: $style) {
            ForEach(NewsStyle.allCases) { style in
                Text(style.title).tag(style)
            }
        }
        Text(style.summary)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
