import SwiftUI

/// The board: five status columns and an inspector for the selected issue.
public struct BoardView<Model: BoardViewModel>: View {
    @State private var viewModel: Model

    public init(viewModel: Model) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        @Bindable var viewModel = viewModel
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: Padding.xs) {
                ForEach(viewModel.columns) { column in
                    ColumnView(column: column, viewModel: viewModel)
                        .containerRelativeFrame(.horizontal) { length, _ in
                            max(length / columnsPerScreen, minimumColumnWidth)
                        }
                }
            }
            .padding(Padding.m)
        }
        .searchable(
            text: $viewModel.searchText,
            prompt: viewModel.text.searchPrompt
        )
        .toolbar {
            ToolbarItemGroup {
                Button {
                    viewModel.beginNewIssue(in: .backlog)
                } label: {
                    Label(
                        viewModel.text.newIssue,
                        image: GlyphName.plus.assetName
                    )
                }
                Toggle(
                    viewModel.text.showClosed,
                    isOn: $viewModel.showsClosed
                )
                .toggleStyle(.button)
                Toggle(isOn: $viewModel.isInspectorPresented) {
                    Label(
                        viewModel.text.inspector,
                        image: GlyphName.inspector.assetName
                    )
                }
                .toggleStyle(.button)
            }
        }
        .inspector(isPresented: $viewModel.isInspectorPresented) {
            IssueInspectorView(viewModel: viewModel)
                .inspectorColumnWidth(min: 280, ideal: 340, max: 440)
        }
        .sheet(isPresented: $viewModel.isNewIssuePresented) {
            NewIssueSheet(viewModel: viewModel)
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
    }
}

private let columnsPerScreen: CGFloat = 5
private let minimumColumnWidth: CGFloat = 220

private struct ColumnView<Model: BoardViewModel>: View {
    let column: BoardColumnContent
    let viewModel: Model

    var body: some View {
        BoardColumnView(
            title: column.title,
            count: column.count,
            subtitle: column.subtitle,
            addLabel: viewModel.text.addIssue,
            onAdd: column.showsAdd
                ? { viewModel.beginNewIssue(in: column.status) }
                : nil,
            isTargeted: viewModel.dropTarget == column.status
        ) {
            ForEach(column.cards) { card in
                IssueCard(
                    content: card,
                    isSelected: viewModel.selectedIssueNumber == card.number
                )
                .onTapGesture { viewModel.select(card.number) }
                .accessibilityAddTraits(.isButton)
                .draggable(viewModel.dragItem(for: card.number))
                .contextMenu {
                    CardMenu(
                        number: card.number,
                        status: column.status,
                        viewModel: viewModel
                    )
                }
            }
        }
        .dropDestination(for: IssueDragItem.self) { items, _ in
            viewModel.drop(items, on: column.status)
        } isTargeted: { isTargeted in
            if isTargeted {
                viewModel.dropTarget = column.status
            } else if viewModel.dropTarget == column.status {
                viewModel.dropTarget = nil
            }
        }
    }
}

private struct CardMenu<Model: BoardViewModel>: View {
    let number: Int
    let status: IssueStatus
    let viewModel: Model
    @Environment(\.openURL) private var openURL

    var body: some View {
        if status != .todo {
            Button(viewModel.text.moveToTodo) {
                viewModel.moveToTodo(number)
            }
        }
        if let url = viewModel.url(for: number) {
            Button(viewModel.text.openOnGitHub) { openURL(url) }
        }
        Button(viewModel.text.copyLink) { viewModel.copyLink(of: number) }
    }
}

private struct NewIssueSheet<Model: BoardViewModel>: View {
    let viewModel: Model

    var body: some View {
        @Bindable var viewModel = viewModel
        VStack(alignment: .leading, spacing: Padding.m) {
            Text(viewModel.text.newIssue).font(.pmTitle)
            TextField(
                viewModel.text.newIssueTitleField,
                text: $viewModel.draftTitle
            )
            TextEditor(text: $viewModel.draftBody)
                .font(.pmBody)
                .frame(minHeight: 120)
                .accessibilityLabel(viewModel.text.newIssueBodyField)
            HStack(spacing: Padding.xs) {
                Spacer()
                Button(viewModel.text.cancel) {
                    viewModel.isNewIssuePresented = false
                }
                .keyboardShortcut(.cancelAction)
                Button(viewModel.text.create) {
                    Task { await viewModel.submitNewIssue() }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.canCreateIssue)
            }
        }
        .padding(Padding.l)
        .frame(minWidth: 420)
    }
}

#Preview("Empty") {
    BoardView(
        viewModel: BoardPreviewSupport.viewModel(
            workspace: Workspace(repositories: [DemoData.tabBook])
        )
    )
    .frame(width: 1280, height: 800)
    .shottyLayout(.screen)
}

#Preview("Typical") {
    BoardView(viewModel: BoardPreviewSupport.viewModel())
        .frame(width: 1280, height: 800)
        .shottyLayout(.screen)
}

#Preview("Inspector open") {
    BoardView(viewModel: BoardPreviewSupport.selectedViewModel())
        .frame(width: 1280, height: 800)
        .shottyLayout(.screen)
}

#Preview("Long strings") {
    BoardView(viewModel: BoardPreviewSupport.longStringsViewModel())
        .frame(width: 1280, height: 800)
        .shottyLayout(.screen)
}

#Preview("Typical, dark") {
    BoardView(viewModel: BoardPreviewSupport.selectedViewModel())
        .frame(width: 1280, height: 800)
        .preferredColorScheme(.dark)
        .shottyLayout(.screen)
}
