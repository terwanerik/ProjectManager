import SwiftUI
import UniformTypeIdentifiers

/// Tracked repositories, and a way to add one from a local folder.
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
        @Bindable var viewModel = viewModel
        return VStack(alignment: .leading, spacing: Padding.m) {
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
                    onOpen: onOpen,
                    onRemove: { viewModel.requestRemoval(of: $0) }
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
        .confirmationDialog(
            viewModel.removalTitle,
            isPresented: $viewModel.isConfirmingRemoval,
            titleVisibility: .visible
        ) {
            Button(viewModel.text.removeConfirm, role: .destructive) {
                Task { await viewModel.confirmRemoval() }
            }
        } message: {
            Text(viewModel.text.removeMessage)
        }
        .fileImporter(
            isPresented: $viewModel.isFolderPickerPresented,
            allowedContentTypes: [.folder]
        ) { result in
            switch result {
            case .success(let url):
                Task {
                    if let repository = await viewModel.addFolder(url) {
                        onOpen(repository)
                    }
                }
            case .failure(let error):
                viewModel.folderPickerFailed(error)
            }
        }
    }

    private var addSection: some View {
        AddSection(
            text: viewModel.text,
            isAdding: viewModel.isAddingFolder,
            onChoose: { viewModel.chooseFolder() }
        )
    }
}

private struct TrackedTable: View {
    let rows: [RepositoryRowContent]
    let text: RepositoriesText
    let onOpen: (Repository) -> Void
    let onRemove: (Repository) -> Void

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
                if row.isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Text(row.openIssues, format: .number).font(.pmHeadline)
                }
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
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .contextMenu(
            forSelectionType: RepositoryRowContent.ID.self,
            menu: { ids in
                if let repository = repository(in: ids) {
                    Button(text.open) { onOpen(repository) }
                    Button(text.removeMenuItem) { onRemove(repository) }
                }
            },
            primaryAction: { ids in
                if let repository = repository(in: ids) {
                    onOpen(repository)
                }
            }
        )
    }

    private func repository(
        in ids: Set<RepositoryRowContent.ID>
    ) -> Repository? {
        guard let id = ids.first else { return nil }
        return rows.first { $0.id == id }?.repository
    }
}

private struct AddSection: View {
    let text: RepositoriesText
    let isAdding: Bool
    let onChoose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            Text(text.addSection).font(.pmHeadline)
            Text(text.addExplanation)
                .font(.pmCallout)
                .foregroundStyle(Palette.ink2)
            HStack(spacing: Padding.xs) {
                Button(text.chooseFolder, action: onChoose)
                    .disabled(isAdding)
                if isAdding {
                    ProgressView().controlSize(.small)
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
        settingsStore: MockSettingsStore(),
        github: MockGitHubService(),
        localRepositories: MockLocalRepositoryService(),
        runner: MockRunnerService()
    )
}

#Preview("Empty") {
    let workspace = DemoData.workspace()
    workspace.repositories = []
    return RepositoriesView(
        viewModel: previewViewModel(workspace),
        onOpen: { _ in }
    )
    .shottyLayout(.screen)
}

#Preview("Typical") {
    RepositoriesView(
        viewModel: previewViewModel(DemoData.workspace()),
        onOpen: { _ in }
    )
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
    return RepositoriesView(
        viewModel: previewViewModel(workspace),
        onOpen: { _ in }
    )
    .shottyLayout(.screen)
}

#Preview("Typical, dark") {
    RepositoriesView(
        viewModel: previewViewModel(DemoData.workspace()),
        onOpen: { _ in }
    )
    .preferredColorScheme(.dark)
    .shottyLayout(.screen)
}
