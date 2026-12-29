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
            if viewModel.runRows.isEmpty && viewModel.blockedRows.isEmpty {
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
            ForEach(viewModel.blockedRows) { row in
                MenuBarRowView(
                    row: row,
                    attentionLabel: viewModel.attentionLabel,
                    action: { openRepository(row.repositoryID) }
                )
            }
            if !viewModel.usageRows.isEmpty {
                Divider()
                UsageSection(viewModel: viewModel)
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

private struct UsageSection<Model: MenuBarViewModel>: View {
    let viewModel: Model

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            Text(viewModel.usageTitle)
                .font(.pmHeadline)
            ForEach(viewModel.usageRows) { row in
                UsageRowView(row: row, isOver: viewModel.isOverLimit)
            }
            if !viewModel.pausedText.isEmpty {
                Text(viewModel.pausedText)
                    .font(.pmCallout)
                    .foregroundStyle(Palette.attention)
            }
            Button(
                viewModel.overrideTitle,
                action: viewModel.toggleOverride
            )
        }
        .padding(Padding.xs)
    }
}

private struct UsageRowView: View {
    let row: UsageRow
    let isOver: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.xxs) {
            HStack {
                Text(row.title).font(.pmBody)
                Spacer()
                Text(row.value)
                    .font(.pmRef)
                    .foregroundStyle(Palette.ink2)
            }
            ProgressView(value: row.fraction)
                .tint(isOver ? Palette.attention : Palette.agentCode)
            if !row.detail.isEmpty {
                Text(row.detail)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
            }
        }
        .accessibilityElement(children: .combine)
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
                    elapsed(since: startedAt)
                        .font(.pmRef)
                        .foregroundStyle(Palette.ink2)
                } else if row.isBlocked {
                    Glyph(.question)
                        .foregroundStyle(Palette.attention)
                        .accessibilityLabel(attentionLabel)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func elapsed(since startedAt: Date) -> Text {
        if let frozen = row.frozenElapsed {
            Text(frozen)
        } else {
            Text(startedAt, style: .timer)
        }
    }
}

private func sampleRows() -> (runs: [MenuBarRow], blocked: [MenuBarRow]) {
    (
        [
            MenuBarRow(
                id: "run",
                role: .code,
                isRunning: true,
                heading: "Code · #142",
                detail: "Fieldnote · fixing build errors",
                caption: ModelChoice.opus5_5.displayName,
                startedAt: DemoData.now,
                isBlocked: false,
                repositoryID: "northwind-labs/Fieldnote",
                frozenElapsed: "4:12"
            )
        ],
        [
            MenuBarRow(
                id: "blocked",
                role: .code,
                isRunning: false,
                heading: "#142 · Add the login form",
                detail: "Blocked, waiting for you",
                caption: "Fieldnote",
                startedAt: nil,
                isBlocked: true,
                repositoryID: "northwind-labs/Fieldnote"
            )
        ]
    )
}

private func sampleUsage() -> [UsageRow] {
    [
        UsageRow(
            id: "session",
            title: "Session",
            value: "23% used",
            detail: "Resets 3:40 PM",
            fraction: 0.23
        ),
        UsageRow(
            id: "week",
            title: "Week",
            value: "61% used",
            detail: "Resets Dec 28, 9:00 AM",
            fraction: 0.61
        )
    ]
}

private func overUsage() -> [UsageRow] {
    [
        UsageRow(
            id: "session",
            title: "Session",
            value: "86% used",
            detail: "Resets 3:40 PM",
            fraction: 0.86
        ),
        UsageRow(
            id: "week",
            title: "Week",
            value: "61% used",
            detail: "Resets Dec 28, 9:00 AM",
            fraction: 0.61
        )
    ]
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
        MockMenuBarViewModel(
            runRows: rows.runs,
            blockedRows: rows.blocked,
            usageFraction: 0.61,
            usageRows: sampleUsage()
        )
    )
}

#Preview("Over the limit") {
    let rows = sampleRows()
    return panel(
        MockMenuBarViewModel(
            runRows: rows.runs,
            usageFraction: 0.86,
            usageRows: overUsage(),
            isOverLimit: true
        )
    )
}

#Preview("Override active") {
    panel(
        MockMenuBarViewModel(
            usageFraction: 0.86,
            usageRows: overUsage(),
            isOverLimit: true,
            isOverrideActive: true
        )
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
            isBlocked: false,
            repositoryID: $0.repositoryID,
            frozenElapsed: $0.frozenElapsed
        )
    }
    return panel(MockMenuBarViewModel(runRows: rows))
}

#Preview("Dark") {
    let rows = sampleRows()
    return panel(
        MockMenuBarViewModel(runRows: rows.runs, blockedRows: rows.blocked)
    )
    .background(Palette.windowBackground)
    .preferredColorScheme(.dark)
}
