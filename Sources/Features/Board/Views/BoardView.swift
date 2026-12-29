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
            // Not containerRelativeFrame: reading the scroll view's size
            // fed back into the split view and looped layout until AppKit
            // threw (v0.0.3 crash).
            .frame(maxHeight: .infinity, alignment: .top)
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { viewModel.deselect() }
            }
        }
        .overlay {
            if viewModel.isLoading {
                LoadingOverlay(
                    title: viewModel.text.loading,
                    error: viewModel.loadError
                )
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !viewModel.isLoading, let error = viewModel.loadError {
                Text(error)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
                    .padding(.horizontal, Padding.m)
                    .padding(.top, Padding.xs)
            }
        }
        .toolbar {
            ToolbarItem {
                RefreshButton(viewModel: viewModel)
            }
            ToolbarItem {
                Toggle(isOn: $viewModel.showsClosed) {
                    Label(
                        viewModel.text.showClosed,
                        image: GlyphName.archive.assetName
                    )
                }
                .toggleStyle(.button)
                .labelStyle(.iconOnly)
                .help(viewModel.text.showClosed)
            }
        }
        .inspector(isPresented: $viewModel.isInspectorPresented) {
            IssueInspectorView(viewModel: viewModel)
                .inspectorColumnWidth(
                    min: inspectorMinimumWidth,
                    ideal: inspectorIdealWidth,
                    max: inspectorMaximumWidth
                )
        }
        .sheet(isPresented: $viewModel.isNewIssuePresented) {
            NewIssueSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.isNewGroupPresented) {
            NewGroupSheet(viewModel: viewModel)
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
private let inspectorMinimumWidth: CGFloat = 320
private let inspectorIdealWidth: CGFloat = 440
private let inspectorMaximumWidth: CGFloat = 720

private struct LoadingOverlay: View {
    let title: String
    let error: String?

    var body: some View {
        VStack(spacing: Padding.xs) {
            ProgressView()
            Text(title)
                .font(.pmCallout)
                .foregroundStyle(Palette.ink2)
            if let error {
                Text(error)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(Padding.l)
    }
}

private struct RefreshButton<Model: BoardViewModel>: View {
    let viewModel: Model

    var body: some View {
        Button {
            Task { await viewModel.refresh() }
        } label: {
            if viewModel.isRefreshing {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel(viewModel.text.refresh)
            } else {
                Label(
                    viewModel.text.refresh,
                    image: GlyphName.refresh.assetName
                )
            }
        }
        .disabled(viewModel.isRefreshing)
        .help(viewModel.text.refresh)
    }
}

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
                CardRow(
                    card: card,
                    column: column,
                    viewModel: viewModel
                )
            }
        }
        .background {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { viewModel.deselect() }
        }
        .dropDestination(for: IssueDragItem.self) { items, _ in
            viewModel.drop(items, on: column.status, before: nil)
        } isTargeted: { isTargeted in
            if isTargeted {
                viewModel.dropTarget = column.status
            } else if viewModel.dropTarget == column.status {
                viewModel.dropTarget = nil
            }
        }
    }
}

private struct CardRow<Model: BoardViewModel>: View {
    let card: IssueCardContent
    let column: BoardColumnContent
    let viewModel: Model

    var body: some View {
        if let header = card.stack?.header, let stack = card.stack {
            StackGroupHeader(header)
                .contextMenu {
                    Button(viewModel.text.deleteGroup, role: .destructive) {
                        Task { await viewModel.deleteGroup(stack.id) }
                    }
                }
        }
        let content = IssueCard(
            content: card,
            isSelected: viewModel.selectedIssueNumber == card.number
        )
        .highPriorityGesture(
            TapGesture().modifiers(.command).onEnded {
                viewModel.toggleChecked(card.number)
            }
        )
        .onTapGesture { viewModel.select(card.number) }
        .accessibilityAddTraits(.isButton)
        .draggable(viewModel.dragItem(for: card.number))
        .contextMenu {
            CardMenu(
                number: card.number,
                status: column.status,
                firstTodo: column.cards.first?.number,
                isChecked: card.isChecked,
                viewModel: viewModel
            )
        }
        if column.status == .todo {
            content.dropDestination(for: IssueDragItem.self) { items, _ in
                // This overload's action returns Void; refusals show
                // through `errorMessage`.
                _ = viewModel.drop(items, on: .todo, before: card.number)
            }
        } else {
            content
        }
    }
}

private struct CardMenu<Model: BoardViewModel>: View {
    let number: Int
    let status: IssueStatus
    /// The first Todo card, where "Move to top" inserts before.
    let firstTodo: Int?
    let isChecked: Bool
    let viewModel: Model
    @Environment(\.openURL) private var openURL

    var body: some View {
        if status != .todo {
            Button(viewModel.text.moveToTodo) {
                viewModel.moveToTodo(number)
            }
        } else {
            Button(viewModel.text.moveToTop) {
                viewModel.moveInQueue(number, before: firstTodo)
            }
            Button(viewModel.text.moveToBottom) {
                viewModel.moveInQueue(number, before: nil)
            }
            Divider()
            Button(
                isChecked
                    ? viewModel.text.deselectCard : viewModel.text.selectCard
            ) {
                viewModel.toggleChecked(number)
            }
            Menu(viewModel.text.addToGroup) {
                ForEach(viewModel.groups) { group in
                    Button(group.name) {
                        Task {
                            await viewModel.addToGroup(
                                group.id,
                                issue: number
                            )
                        }
                    }
                }
                if !viewModel.groups.isEmpty { Divider() }
                Button(viewModel.text.newGroup) {
                    viewModel.beginNewGroup(for: number)
                }
            }
            if viewModel.isInGroup(number) {
                Button(viewModel.text.removeFromGroup) {
                    Task { await viewModel.removeFromGroup(number) }
                }
            }
            Divider()
        }
        if viewModel.canStopAgent(on: number) {
            Button(viewModel.text.stopAgent) {
                Task { await viewModel.stopAgent(on: number) }
            }
        }
        if !Self.closedStatuses.contains(status) {
            Button(viewModel.text.runTriage) {
                viewModel.run(.triage, on: number)
            }
            .disabled(!viewModel.canRun(on: number))
            Button(viewModel.text.runCode) {
                viewModel.run(.code, on: number)
            }
            .disabled(!viewModel.canRun(on: number))
            Button(viewModel.text.close) {
                Task { await viewModel.close(number, reason: .completed) }
            }
            Button(viewModel.text.closeNotPlanned) {
                Task { await viewModel.close(number, reason: .notPlanned) }
            }
        }
        if let url = viewModel.url(for: number) {
            Button(viewModel.text.openOnGitHub) { openURL(url) }
        }
        Button(viewModel.text.copyLink) { viewModel.copyLink(of: number) }
    }

    private static var closedStatuses: Set<IssueStatus> {
        [.done, .notPlanned, .duplicate]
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

private struct NewGroupSheet<Model: BoardViewModel>: View {
    let viewModel: Model

    var body: some View {
        @Bindable var viewModel = viewModel
        VStack(alignment: .leading, spacing: Padding.m) {
            Text(viewModel.text.newGroupTitle).font(.pmTitle)
            TextField(
                viewModel.text.groupNameField,
                text: $viewModel.groupNameDraft
            )
            Text(viewModel.text.groupExplanation)
                .font(.pmCaption)
                .foregroundStyle(Palette.ink2)
            HStack(spacing: Padding.xs) {
                Spacer()
                Button(viewModel.text.cancel) {
                    viewModel.isNewGroupPresented = false
                }
                .keyboardShortcut(.cancelAction)
                Button(viewModel.text.create) {
                    Task { await viewModel.submitNewGroup() }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.canCreateGroup)
            }
        }
        .padding(Padding.l)
        .frame(minWidth: 420)
    }
}

#Preview("Empty") {
    BoardView(
        viewModel: BoardPreviewSupport.viewModel(
            workspace: Workspace(repositories: [DemoData.fieldnote])
        )
    )
    .shottyLayout(.screen)
}

#Preview("Loading") {
    BoardView(viewModel: BoardPreviewSupport.loadingViewModel())
        .shottyLayout(.screen)
}

#Preview("Typical") {
    BoardView(viewModel: BoardPreviewSupport.viewModel())
        .shottyLayout(.screen)
}

#Preview("Inspector open") {
    BoardView(viewModel: BoardPreviewSupport.selectedViewModel())
        .shottyLayout(.screen)
}

#Preview("Long strings") {
    BoardView(viewModel: BoardPreviewSupport.longStringsViewModel())
        .shottyLayout(.screen)
}

#Preview("Groups") {
    BoardView(viewModel: BoardPreviewSupport.groupedViewModel())
        .shottyLayout(.screen)
}

#Preview("Typical, dark") {
    BoardView(viewModel: BoardPreviewSupport.selectedViewModel())
        .preferredColorScheme(.dark)
        .shottyLayout(.screen)
}
