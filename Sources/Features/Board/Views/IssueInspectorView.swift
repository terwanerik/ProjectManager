import SwiftUI

/// The board's inspector: the selected issue, its question and its history.
public struct IssueInspectorView<Model: BoardViewModel>: View {
    @State private var viewModel: Model
    @Environment(\.openURL) private var openURL

    public init(viewModel: Model) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        @Bindable var viewModel = viewModel
        if let content = viewModel.inspector {
            ScrollView {
                InspectorBody(
                    content: content,
                    text: viewModel.text,
                    selection: $viewModel.answerSelection,
                    onPrimary: { primary(content) },
                    onSecondary: { secondary(content) }
                )
                .padding(Padding.m)
            }
        } else {
            Text(viewModel.text.noSelection)
                .font(.pmBody)
                .foregroundStyle(Palette.ink2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func primary(_ content: IssueInspectorContent) {
        let isApproval = content.needs?.isApproval ?? false
        Task {
            if isApproval {
                await viewModel.approve()
            } else {
                await viewModel.sendAnswer()
            }
        }
    }

    private func secondary(_ content: IssueInspectorContent) {
        if content.needs?.isApproval ?? false {
            Task { await viewModel.reject() }
        } else if let url = viewModel.url(for: content.number) {
            openURL(url)
        }
    }
}

private struct InspectorBody: View {
    let content: IssueInspectorContent
    let text: BoardText
    let selection: Binding<String?>
    let onPrimary: () -> Void
    let onSecondary: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.m) {
            Text(content.ref)
                .font(.pmRef)
                .foregroundStyle(Palette.ink2)
                .lineLimit(1)
                .fixedSize()
            Text(content.title)
                .font(.pmTitle)
            RelayTrack(progress: content.progress, labelled: true)
            if let needs = content.needs {
                NeedsYouView(
                    content: needs,
                    selection: selection,
                    onPrimary: onPrimary,
                    onSecondary: onSecondary
                )
            }
            VStack(alignment: .leading, spacing: Padding.xxs) {
                Text(content.assignees).font(.pmCallout)
                Text(text.agentsNeverAssign)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
            }
            HistoryList(title: text.history, events: content.history)
        }
    }
}

private struct HistoryList: View {
    let title: String
    let events: [HistoryEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            Text(title).font(.pmHeadline)
            Grid(
                alignment: .topLeading,
                horizontalSpacing: Padding.s,
                verticalSpacing: Padding.xs
            ) {
                ForEach(events) { event in
                    GridRow {
                        if let role = event.role {
                            AgentBadge(role: role)
                        } else {
                            Color.clear.gridCellUnsizedAxes(
                                [.horizontal, .vertical]
                            )
                        }
                        Text(event.text).font(.pmCallout)
                    }
                }
            }
        }
    }
}

#Preview("Typical") {
    IssueInspectorView(viewModel: BoardPreviewSupport.selectedViewModel())
        .frame(width: 320, height: 600)
}

#Preview("Nothing selected") {
    IssueInspectorView(viewModel: MockBoardViewModel())
        .frame(width: 320, height: 300)
}

#Preview("Long strings") {
    IssueInspectorView(
        viewModel: BoardPreviewSupport.longStringsViewModel()
    )
        .frame(width: 320, height: 600)
}

#Preview("Typical, dark") {
    IssueInspectorView(viewModel: BoardPreviewSupport.selectedViewModel())
        .frame(width: 320, height: 600)
        .background(Palette.windowBackground)
        .preferredColorScheme(.dark)
}
