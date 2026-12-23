import SwiftUI

/// One board column: header, subtitle and a scrolling stack of cards.
public struct BoardColumnView<Cards: View>: View {
    private let title: String
    private let count: Int
    private let subtitle: String?
    private let addLabel: String
    private let onAdd: (() -> Void)?
    private let isTargeted: Bool
    private let cards: Cards

    /// `onAdd` nil hides the `+` button.
    public init(
        title: String,
        count: Int,
        subtitle: String? = nil,
        addLabel: String,
        onAdd: (() -> Void)? = nil,
        isTargeted: Bool = false,
        @ViewBuilder cards: () -> Cards
    ) {
        self.title = title
        self.count = count
        self.subtitle = subtitle
        self.addLabel = addLabel
        self.onAdd = onAdd
        self.isTargeted = isTargeted
        self.cards = cards()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            HStack(spacing: Padding.xs) {
                Text(title).font(.pmHeadline)
                Text(count, format: .number)
                    .font(.pmCallout)
                    .foregroundStyle(Palette.ink2)
                Spacer(minLength: 0)
                if let onAdd {
                    Button(action: onAdd) {
                        Label(addLabel, image: GlyphName.plus.assetName)
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.borderless)
                }
            }
            if let subtitle {
                Text(subtitle)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
            }
            ScrollView {
                LazyVStack(spacing: Padding.xs) {
                    cards
                }
                .padding(.vertical, Padding.xxs)
            }
            .scrollIndicators(.hidden)
        }
        .padding(Padding.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            Palette.columnBackground,
            in: RoundedRectangle(cornerRadius: Radius.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.panel)
                .stroke(Color.accentColor, lineWidth: isTargeted ? 2 : 0)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

private struct Placeholder: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.pmBody)
            .padding(Padding.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Palette.cardBackground,
                in: RoundedRectangle(cornerRadius: Radius.card)
            )
    }
}

#Preview("Empty") {
    BoardColumnView(
        title: "Todo",
        count: 0,
        subtitle: "Code picks up from the top",
        addLabel: "Add issue",
        onAdd: {}
    ) {
        EmptyView()
    }
    .frame(width: 240, height: 200)
    .padding(Padding.m)
}

#Preview("Cards") {
    BoardColumnView(
        title: "Backlog",
        count: 2,
        subtitle: "Triage runs on arrival",
        addLabel: "Add issue",
        onAdd: {}
    ) {
        Placeholder(text: "Export a note as PDF")
        Placeholder(text: "Autosave stalls after a long pause")
    }
    .frame(width: 240, height: 240)
    .padding(Padding.m)
}

#Preview("Long title, targeted") {
    BoardColumnView(
        title: "A column with a very long title indeed",
        count: 120,
        subtitle: String(repeating: "A long subtitle. ", count: 4),
        addLabel: "Add issue",
        isTargeted: true
    ) {
        Placeholder(text: "Waits for you")
    }
    .frame(width: 240, height: 240)
    .padding(Padding.m)
}

#Preview("Dark") {
    BoardColumnView(
        title: "In review",
        count: 1,
        subtitle: "Waits for you",
        addLabel: "Add issue"
    ) {
        Placeholder(text: "Remember sort order per folder")
    }
    .frame(width: 240, height: 200)
    .padding(Padding.m)
    .background(Palette.windowBackground)
    .preferredColorScheme(.dark)
}
