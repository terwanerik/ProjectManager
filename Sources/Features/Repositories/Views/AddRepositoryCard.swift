import SwiftUI

/// The grid's last card: adds a repository from a local folder.
public struct AddRepositoryCard: View {
    private let text: RepositoriesText
    private let isAdding: Bool
    private let onChoose: () -> Void

    public init(
        text: RepositoriesText,
        isAdding: Bool,
        onChoose: @escaping () -> Void
    ) {
        self.text = text
        self.isAdding = isAdding
        self.onChoose = onChoose
    }

    public var body: some View {
        Button(action: onChoose) {
            VStack(spacing: Padding.xs) {
                if isAdding {
                    ProgressView().controlSize(.small)
                } else {
                    Glyph(.plus)
                }
                Text(text.addSection).font(.pmHeadline)
                Text(text.addExplanation)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(text.chooseFolder)
                    .font(.pmCallout)
                    .foregroundStyle(.tint)
            }
            .padding(Padding.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card)
                    .stroke(
                        Palette.separator,
                        style: StrokeStyle(dash: [Padding.xxs])
                    )
            }
            .contentShape(
                .interaction,
                RoundedRectangle(cornerRadius: Radius.card)
            )
            .contentShape(
                .focusEffect,
                RoundedRectangle(cornerRadius: Radius.card)
            )
        }
        .buttonStyle(.plain)
        .disabled(isAdding)
    }
}

private func previewCard(isAdding: Bool) -> some View {
    AddRepositoryCard(
        text: RepositoriesText(),
        isAdding: isAdding,
        onChoose: {}
    )
    .frame(width: 260, height: 180)
    .padding(Padding.m)
}

#Preview("Typical") {
    previewCard(isAdding: false)
}

#Preview("Adding") {
    previewCard(isAdding: true)
}

#Preview("Dark") {
    previewCard(isAdding: false).preferredColorScheme(.dark)
}
