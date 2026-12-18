import SwiftUI

public struct AgentsView<ViewModel: AgentsViewModel>: View {
    @State private var viewModel: ViewModel

    public init(viewModel: ViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        Group {
            if viewModel.sections.isEmpty {
                ContentUnavailableView {
                    Label(
                        viewModel.emptyTitle,
                        image: GlyphName.agents.assetName
                    )
                } description: {
                    Text(viewModel.emptyMessage)
                }
            } else {
                HStack(spacing: 0) {
                    RunList(viewModel: viewModel)
                        .frame(minWidth: 280, idealWidth: 320, maxWidth: 360)
                    Divider()
                    LogView(viewModel: viewModel)
                }
            }
        }
        .background(Palette.windowBackground)
        .task(id: viewModel.selectedRunID) {
            await viewModel.loadLog()
        }
    }
}

private struct RunList<ViewModel: AgentsViewModel>: View {
    @Bindable var viewModel: ViewModel

    var body: some View {
        List(selection: $viewModel.selectedRunID) {
            ForEach(viewModel.sections) { section in
                Section(section.title) {
                    ForEach(section.rows) { row in
                        AgentRow(model: row).tag(row.id)
                            .contextMenu {
                                if row.state.isActive {
                                    Button(viewModel.stopTitle) {
                                        Task {
                                            await viewModel.stop(
                                                runID: row.id
                                            )
                                        }
                                    }
                                }
                            }
                    }
                }
            }
        }
        .listStyle(.inset)
    }
}

private func demoViewModel(
    selected: UInt8? = nil,
    empty: Bool = false,
    longStrings: Bool = false
) -> MockAgentsViewModel {
    let workspace = empty ? Workspace() : DemoData.workspace()
    if longStrings {
        workspace.runs = workspace.runs.map {
            var run = $0
            run.summary += " and then some more words to push the row past "
                + "the width of the list so it has to wrap"
            return run
        }
    }
    return MockAgentsViewModel(
        workspace: workspace,
        repository: DemoData.fieldnote,
        selectedRunID: selected.map(DemoData.uuid)
    )
}

#Preview("Empty") {
    AgentsView(viewModel: demoViewModel(empty: true))
        .shottyLayout(.screen)
}

#Preview("Typical") {
    AgentsView(viewModel: demoViewModel(selected: 5))
        .shottyLayout(.screen)
}

#Preview("Long strings") {
    AgentsView(viewModel: demoViewModel(selected: 9, longStrings: true))
        .shottyLayout(.screen)
}

#Preview("Dark") {
    AgentsView(viewModel: demoViewModel(selected: 5))
        .preferredColorScheme(.dark)
        .shottyLayout(.screen)
}
