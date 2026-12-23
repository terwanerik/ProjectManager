import SwiftUI

public struct MenuBarPanel<Model: MenuBarViewModel>: View {
    @State private var viewModel: Model
    private let openRepository: (String) -> Void
    private let openApp: () -> Void

    public init(
        viewModel: Model,
        openRepository: @escaping (String) -> Void,
        openApp: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.openRepository = openRepository
        self.openApp = openApp
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            if viewModel.runRows.isEmpty && viewModel.questionRows.isEmpty {
                Text(viewModel.emptyText)
                    .font(.pmCallout)
                    .foregroundStyle(Palette.ink2)
                    .padding(Padding.xs)
            }
            ForEach(viewModel.runRows) { row in
                MenuBarRowView(
                    row: row,
                    attentionLabel: viewModel.attentionLabel,
                    action: { openRepository(row.repositoryID) }
                )
            }
            ForEach(viewModel.questionRows) { row in
                MenuBarRowView(
                    row: row,
                    attentionLabel: viewModel.attentionLabel,
                    action: { openRepository(row.repositoryID) }
                )
            }
            Divider()
            HStack {
                Button(viewModel.pauseTitle, action: viewModel.togglePause)
                Button(viewModel.openTitle, action: openApp)
                    .buttonStyle(.borderedProminent)
            }
            Button(viewModel.quitTitle, action: viewModel.quit)
                .buttonStyle(.plain)
                .foregroundStyle(Palette.ink2)
                .font(.pmCallout)
                .padding(.horizontal, Padding.xs)
        }
        .padding(Padding.s)
        .frame(width: 320)
    }
}

private struct MenuBarRowView: View {
    let row: MenuBarRow
    let attentionLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Padding.xs) {
                Glyph(row.role.glyph, size: .toolbar)
                    .foregroundStyle(row.role.color)
                    .pmPulse(row.isRunning)
                VStack(alignment: .leading) {
                    Text(row.heading).font(.pmHeadline)
                    Text(row.detail).font(.pmBody).lineLimit(1)
                    Text(row.caption)
                        .font(.pmRef)
                        .foregroundStyle(Palette.ink2)
                }
                Spacer()
                if let startedAt = row.startedAt {
                    Text(startedAt, style: .timer)
                        .font(.pmRef)
                        .foregroundStyle(Palette.ink2)
                } else if row.isQuestion {
                    Glyph(.question)
                        .foregroundStyle(Palette.attention)
                        .accessibilityLabel(attentionLabel)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private func sampleRows() -> (runs: [MenuBarRow], questions: [MenuBarRow]) {
    (
        [
            MenuBarRow(
                id: "run",
                role: .code,
                isRunning: true,
                heading: "Code · #142",
                detail: "Fieldnote · fixing build errors",
                caption: "Opus 5.5",
                startedAt: .now,
                isQuestion: false,
                repositoryID: "northwind-labs/Fieldnote"
            )
        ],
        [
            MenuBarRow(
                id: "question",
                role: .code,
                isRunning: false,
                heading: "Code · #142",
                detail: "Has a question for you",
                caption: "Fieldnote",
                startedAt: nil,
                isQuestion: true,
                repositoryID: "northwind-labs/Fieldnote"
            )
        ]
    )
}

private func panel(_ model: MockMenuBarViewModel) -> some View {
    MenuBarPanel(viewModel: model, openRepository: { _ in }, openApp: {})
}

#Preview("Empty") {
    panel(MockMenuBarViewModel())
}

#Preview("Typical") {
    let rows = sampleRows()
    return panel(
        MockMenuBarViewModel(runRows: rows.runs, questionRows: rows.questions)
    )
}

#Preview("Long strings") {
    let rows = sampleRows().runs.map {
        MenuBarRow(
            id: $0.id,
            role: $0.role,
            isRunning: true,
            heading: "Coordinator · #142 with a very long heading indeed",
            detail: "A-very-long-repository-name · fixing build errors and "
                + "then some more work that does not fit",
            caption: $0.caption,
            startedAt: $0.startedAt,
            isQuestion: false,
            repositoryID: $0.repositoryID
        )
    }
    return panel(MockMenuBarViewModel(runRows: rows))
}

#Preview("Dark") {
    let rows = sampleRows()
    return panel(
        MockMenuBarViewModel(runRows: rows.runs, questionRows: rows.questions)
    )
    .background(Palette.windowBackground)
    .preferredColorScheme(.dark)
}
