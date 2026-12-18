import SwiftUI

public struct RepositoryWindowView<Model: ShellViewModel, Detail: View>:
    View
{
    @State private var viewModel: Model
    private let detail: (Model, RepositorySection) -> Detail

    public init(
        viewModel: Model,
        @ViewBuilder detail: @escaping (Model, RepositorySection) -> Detail
    ) {
        _viewModel = State(initialValue: viewModel)
        self.detail = detail
    }

    public var body: some View {
        @Bindable var viewModel = viewModel
        @Bindable var board = viewModel.board
        NavigationSplitView {
            SidebarView(viewModel: viewModel)
        } detail: {
            DetailContainer(viewModel: viewModel) {
                detail(viewModel, viewModel.selection ?? .board)
            }
        }
        .navigationTitle(viewModel.repositoryName)
        .navigationSubtitle(viewModel.repositoryID)
        .searchable(
            text: $board.searchText,
            isPresented: $viewModel.isSearchPresented,
            prompt: viewModel.searchPrompt
        )
        .toolbar {
            ToolbarItemGroup {
                Button(action: viewModel.newIssue) {
                    Label(
                        viewModel.newIssueTitle,
                        image: GlyphName.plus.assetName
                    )
                }
                Button(action: viewModel.togglePause) {
                    Label(
                        viewModel.pauseTitle,
                        image: GlyphName.pause.assetName
                    )
                }
                Button(action: viewModel.toggleInspector) {
                    Label(
                        viewModel.inspectorTitle,
                        image: GlyphName.inspector.assetName
                    )
                }
            }
        }
        .alert(
            viewModel.errorTitle,
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            ),
            actions: {},
            message: { Text(viewModel.errorMessage ?? "") }
        )
        .alert(
            viewModel.storageTitle,
            isPresented: Binding(
                get: { viewModel.storageWarning != nil },
                set: { if !$0 { viewModel.storageWarning = nil } }
            ),
            actions: {},
            message: { Text(viewModel.storageWarning ?? "") }
        )
        .background(
            WindowTabbing(
                title: viewModel.repositoryName,
                needsAttention: viewModel.needsAttention
            )
        )
        .focusedSceneValue(\.shellCommands, viewModel.commands)
    }
}

private struct SidebarView<Model: ShellViewModel>: View {
    @Bindable var viewModel: Model

    var body: some View {
        List(selection: $viewModel.selection) {
            ForEach(viewModel.sections) { section in
                HStack {
                    Label(
                        viewModel.title(for: section),
                        image: section.glyph.assetName
                    )
                    Spacer()
                    let badge = viewModel.badge(for: section)
                    if badge > 0 {
                        Text(badge, format: .number)
                            .font(.pmCaption)
                            .foregroundStyle(Palette.ink2)
                    }
                }
                .tag(section)
            }
        }
    }
}

private struct DetailContainer<Model: ShellViewModel, Content: View>: View {
    @Bindable var viewModel: Model
    @ViewBuilder var content: Content

    var body: some View {
        if viewModel.hasAccount {
            VStack(spacing: 0) {
                if let text = viewModel.connectionText {
                    Text(text)
                        .font(.pmCaption)
                        .foregroundStyle(Palette.attention)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Padding.m)
                        .padding(.vertical, Padding.xs)
                        .background(Palette.attentionSoft)
                }
                content
            }
        } else {
            ContentUnavailableView {
                Label(
                    viewModel.signInTitle,
                    image: GlyphName.repos.assetName
                )
            } description: {
                Text(viewModel.signInMessage)
            } actions: {
                Button(viewModel.signInButtonTitle) {
                    viewModel.isSignInHelpShown = true
                }
            }
            .alert(
                viewModel.signInTitle,
                isPresented: $viewModel.isSignInHelpShown,
                actions: {},
                message: { Text(viewModel.signInHelp) }
            )
        }
    }
}

private func previewModel() -> MockShellViewModel {
    let model = MockShellViewModel()
    model.badges = [.board: 1, .agents: 2]
    model.needsAttention = true
    return model
}

private func previewWindow(
    _ model: MockShellViewModel
) -> some View {
    RepositoryWindowView(viewModel: model) { _, section in
        Text(section.rawValue.capitalized).font(.pmTitle)
    }
    .shottyLayout(.screen)
}

#Preview("Typical") {
    previewWindow(previewModel())
}

#Preview("No account") {
    let model = MockShellViewModel()
    model.hasAccount = false
    return previewWindow(model)
}

#Preview("Rate limited, long strings") {
    let model = previewModel()
    model.repositoryName = "A-very-long-repository-name-that-keeps-going"
    model.repositoryID =
        "an-organisation-with-a-long-name/" + model.repositoryName
    model.connectionText = "GitHub rate limit reached. Resumes at 10:05."
    return previewWindow(model)
}

#Preview("Dark") {
    previewWindow(previewModel()).preferredColorScheme(.dark)
}
