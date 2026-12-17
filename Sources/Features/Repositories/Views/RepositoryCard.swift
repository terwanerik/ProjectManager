import SwiftUI

/// One tracked repository. Clicking opens it.
public struct RepositoryCard: View {
    private let row: RepositoryRowContent
    private let text: RepositoriesText
    private let onOpen: () -> Void
    private let onRemove: () -> Void

    public init(
        row: RepositoryRowContent,
        text: RepositoriesText,
        onOpen: @escaping () -> Void,
        onRemove: @escaping () -> Void
    ) {
        self.row = row
        self.text = text
        self.onOpen = onOpen
        self.onRemove = onRemove
    }

    public var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: Padding.xs) {
                HStack {
                    Text(row.repository.name)
                        .font(.pmHeadline)
                        .lineLimit(1)
                    Spacer()
                    if row.isLoading {
                        ProgressView().controlSize(.small)
                    }
                }
                Text(row.repository.id)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Divider()
                if !row.isLoading {
                    LabeledContent(text.openIssues) {
                        Text(row.openIssues, format: .number)
                    }
                }
                LabeledContent(text.agents) {
                    Text(row.runningAgents, format: .number)
                }
                LabeledContent(text.questions) {
                    Text(row.questions, format: .number)
                        .foregroundStyle(
                            row.questions > 0
                                ? Palette.attention : Palette.ink
                        )
                }
                LabeledContent(text.runner) { Text(row.runner) }
            }
            .font(.pmCallout)
            .padding(Padding.s)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(
                Palette.cardBackground,
                in: .rect(cornerRadius: Radius.card)
            )
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card)
                    .stroke(Palette.separator)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(text.open, action: onOpen)
            Button(text.removeMenuItem, action: onRemove)
        }
    }
}

private func previewCard(_ row: RepositoryRowContent) -> some View {
    RepositoryCard(
        row: row,
        text: RepositoriesText(),
        onOpen: {},
        onRemove: {}
    )
    .frame(width: 260)
    .padding(Padding.m)
}

private func previewRow(
    name: String = "TabBook",
    questions: Int = 0,
    isLoading: Bool = false
) -> RepositoryRowContent {
    RepositoryRowContent(
        repository: Repository(
            id: "terwanerik/\(name)",
            owner: "terwanerik",
            name: name,
            isPrivate: true,
            defaultBranch: "main"
        ),
        openIssues: 12,
        runningAgents: 1,
        questions: questions,
        runner: "Idle",
        isLoading: isLoading
    )
}

#Preview("Typical") {
    previewCard(previewRow(questions: 2))
}

#Preview("Loading, long strings") {
    previewCard(
        previewRow(
            name: "a-repository-with-a-very-long-name-that-goes-on",
            isLoading: true
        )
    )
}

#Preview("Dark") {
    previewCard(previewRow()).preferredColorScheme(.dark)
}
