import SwiftUI

/// Tracked repositories, and the ones you can add.
public struct RepositoriesView<Model: RepositoriesViewModel>: View {
    @State private var viewModel: Model
    private let onOpen: (Repository) -> Void

    public init(
        viewModel: Model,
        onOpen: @escaping (Repository) -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onOpen = onOpen
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Padding.m) {
            VStack(alignment: .leading, spacing: Padding.xxs) {
                Text(viewModel.text.title).font(.pmTitle)
                Text(viewModel.subtitle)
                    .font(.pmCallout)
                    .foregroundStyle(Palette.ink2)
            }
            if viewModel.rows.isEmpty {
                addSection
            } else {
                TrackedTable(
                    rows: viewModel.rows,
                    text: viewModel.text,
                    onOpen: onOpen
                )
                addSection
            }
        }
        .padding(Padding.l)
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity,
            alignment: .topLeading
        )
        .alert(
            viewModel.text.errorTitle,
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {
            Button(viewModel.text.dismiss) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private var addSection: some View {
        AddSection(
            items: viewModel.available,
            text: viewModel.text,
            onAdd: { repository in
                Task {
                    if await viewModel.add(repository) { onOpen(repository) }
                }
            }
        )
    }
}

private struct TrackedTable: View {
    let rows: [RepositoryRowContent]
    let text: RepositoriesText
    let onOpen: (Repository) -> Void

    var body: some View {
        Table(rows) {
            TableColumn(text.nameColumn) { row in
                VStack(alignment: .leading, spacing: Padding.xxs) {
                    Text(row.repository.name).font(.pmHeadline)
                    Text(row.repository.id)
                        .font(.pmCaption)
                        .foregroundStyle(Palette.ink2)
                }
            }
            TableColumn(text.openIssuesColumn) { row in
                Text(row.openIssues, format: .number).font(.pmHeadline)
            }
            TableColumn(text.agentsColumn) { row in
                Text(row.runningAgents, format: .number).font(.pmHeadline)
            }
            TableColumn(text.questionsColumn) { row in
                Text(row.questions, format: .number)
                    .font(.pmHeadline)
                    .foregroundStyle(
                        row.questions > 0 ? Palette.attention : Palette.ink
                    )
            }
            TableColumn(text.runnerColumn) { row in
                Text(row.runner)
                    .font(.pmCallout)
                    .foregroundStyle(Palette.ink2)
            }
            TableColumn("") { row in
                Button(text.open) { onOpen(row.repository) }
            }
        }
    }
}

private struct AddSection: View {
    let items: [AvailableRepositoryContent]
    let text: RepositoriesText
    let onAdd: (Repository) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            Text(text.addSection).font(.pmHeadline)
            if items.isEmpty {
                Text(text.nothingToAdd)
                    .font(.pmCallout)
                    .foregroundStyle(Palette.ink2)
            } else {
                List(items) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: Padding.xxs) {
                            Text(item.repository.id).font(.pmBody)
                            Text(item.visibility)
                                .font(.pmCaption)
                                .foregroundStyle(Palette.ink2)
                        }
                        Spacer(minLength: Padding.s)
                        Button(text.add) { onAdd(item.repository) }
                    }
                }
            }
            Text(text.footnote)
                .font(.pmCaption)
                .foregroundStyle(Palette.ink2)
        }
    }
}

@MainActor
private func previewViewModel(
    _ workspace: Workspace
) -> DefaultRepositoriesViewModel {
    DefaultRepositoriesViewModel(
        workspace: workspace,
        settingsStore: MockSettingsStore()
    )
}

#Preview("Empty") {
    let workspace = DemoData.workspace()
    workspace.available.append(contentsOf: workspace.repositories)
    workspace.repositories = []
    return RepositoriesView(
        viewModel: previewViewModel(workspace),
        onOpen: { _ in }
    )
    .frame(width: 1280, height: 800)
    .shottyLayout(.screen)
}

#Preview("Typical") {
    RepositoriesView(
        viewModel: previewViewModel(DemoData.workspace()),
        onOpen: { _ in }
    )
    .frame(width: 1280, height: 800)
    .shottyLayout(.screen)
}

#Preview("Long strings") {
    let long = Repository(
        id: "an-organisation-with-a-long-name/a-repository-with-a-long-name",
        owner: "an-organisation-with-a-long-name",
        name: "a-repository-with-a-long-name",
        isPrivate: true,
        defaultBranch: "main"
    )
    let workspace = DemoData.workspace()
    workspace.repositories.append(long)
    workspace.available.append(long)
    return RepositoriesView(
        viewModel: previewViewModel(workspace),
        onOpen: { _ in }
    )
    .frame(width: 1280, height: 800)
    .shottyLayout(.screen)
}

#Preview("Typical, dark") {
    RepositoriesView(
        viewModel: previewViewModel(DemoData.workspace()),
        onOpen: { _ in }
    )
    .frame(width: 1280, height: 800)
    .preferredColorScheme(.dark)
    .shottyLayout(.screen)
}
