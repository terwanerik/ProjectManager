import SwiftUI
import UniformTypeIdentifiers

/// Tracked repositories as a grid of cards, and the app settings in the
/// sidebar.
public struct RepositoriesView<Model: RepositoriesViewModel>: View {
    @State private var viewModel: Model
    private let onOpen: (Repository) -> Void
    private let onLaunchAtLoginChange: (Bool) -> Void

    public init(
        viewModel: Model,
        onOpen: @escaping (Repository) -> Void,
        onLaunchAtLoginChange: @escaping (Bool) -> Void = { _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onOpen = onOpen
        self.onLaunchAtLoginChange = onLaunchAtLoginChange
    }

    public var body: some View {
        @Bindable var viewModel = viewModel
        return NavigationSplitView {
            List(selection: $viewModel.selection) {
                ForEach(HomeSection.allCases) { section in
                    Label(section.title, image: section.glyph.assetName)
                        .tag(section)
                }
            }
        } detail: {
            switch viewModel.selection ?? .repositories {
            case .repositories:
                RepositoryGrid(viewModel: viewModel, onOpen: onOpen)
            case let section:
                SettingsDetail(
                    section: section,
                    viewModel: viewModel.makeAppSettingsViewModel(),
                    onLaunchAtLoginChange: onLaunchAtLoginChange
                )
            }
        }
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
}

private struct RepositoryGrid<Model: RepositoriesViewModel>: View {
    let viewModel: Model
    let onOpen: (Repository) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Padding.m) {
                VStack(alignment: .leading, spacing: Padding.xxs) {
                    Text(viewModel.text.title).font(.pmTitle)
                    Text(viewModel.subtitle)
                        .font(.pmCallout)
                        .foregroundStyle(Palette.ink2)
                }
                LazyVGrid(
                    columns: [
                        GridItem(
                            .adaptive(minimum: 240),
                            spacing: Padding.m
                        )
                    ],
                    spacing: Padding.m
                ) {
                    ForEach(viewModel.rows) { row in
                        RepositoryCard(
                            row: row,
                            text: viewModel.text,
                            onOpen: { onOpen(row.repository) },
                            onRemove: {
                                viewModel.requestRemoval(of: row.repository)
                            }
                        )
                    }
                    AddRepositoryCard(
                        text: viewModel.text,
                        isAdding: viewModel.isAddingFolder,
                        onChoose: { viewModel.chooseFolder() }
                    )
                }
            }
            .padding(Padding.l)
        }
    }
}

private struct SettingsDetail<Model: AppSettingsViewModel>: View {
    let section: HomeSection
    @State private var viewModel: Model
    let onLaunchAtLoginChange: (Bool) -> Void

    init(
        section: HomeSection,
        viewModel: Model,
        onLaunchAtLoginChange: @escaping (Bool) -> Void
    ) {
        self.section = section
        _viewModel = State(initialValue: viewModel)
        self.onLaunchAtLoginChange = onLaunchAtLoginChange
    }

    var body: some View {
        Group {
            switch section {
            case .repositories: EmptyView()
            case .general: GeneralSettingsPane(viewModel: viewModel)
            case .github: GitHubSettingsPane(viewModel: viewModel)
            case .claude: ClaudeSettingsPane(viewModel: viewModel)
            case .rex: RexSettingsPane(viewModel: viewModel)
            }
        }
        .navigationTitle(section.title)
        .savesAppSettings(
            viewModel,
            onLaunchAtLoginChange: onLaunchAtLoginChange
        )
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
        coordinator: MockCoordinatorService(),
        updates: MockUpdateService()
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

#Preview("General settings") {
    let model = previewViewModel(DemoData.workspace())
    model.selection = .general
    return RepositoriesView(viewModel: model, onOpen: { _ in })
        .shottyLayout(.screen)
}
