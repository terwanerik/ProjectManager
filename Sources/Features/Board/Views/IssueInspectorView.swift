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
                    draft: $viewModel.commentDraft,
                    isPosting: viewModel.isPostingComment,
                    canPost: viewModel.canPostComment,
                    onPost: { Task { await viewModel.postComment() } },
                    onPrimary: { primary(content) },
                    onSecondary: { secondary(content) },
                    onSelect: { viewModel.select($0) }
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
        Task { await viewModel.sendAnswer() }
    }

    private func secondary(_ content: IssueInspectorContent) {
        if let url = viewModel.url(for: content.number) {
            openURL(url)
        }
    }
}

private struct InspectorBody: View {
    let content: IssueInspectorContent
    let text: BoardText
    let selection: Binding<String?>
    let draft: Binding<String>
    let isPosting: Bool
    let canPost: Bool
    let onPost: () -> Void
    let onPrimary: () -> Void
    let onSecondary: () -> Void
    let onSelect: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.m) {
            Text(content.ref)
                .font(.pmRef)
                .foregroundStyle(Palette.ink2)
                .lineLimit(1)
                .fixedSize()
            Text(content.title)
                .font(.pmTitle)
            ForEach(
                [content.stackParent, content.stackChild].compactMap { $0 },
                id: \.number
            ) { link in
                Button(link.title) { onSelect(link.number) }
                    .buttonStyle(.link)
                    .font(.pmCallout)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            RelayTrack(progress: content.progress, labelled: true)
            if let needs = content.needs {
                NeedsYouView(
                    content: needs,
                    selection: selection,
                    onPrimary: onPrimary,
                    onSecondary: onSecondary
                )
            }
            DescriptionSection(
                title: text.descriptionTitle,
                emptyText: text.noDescription,
                content: content.body
            )
            CommentsSection(
                text: text,
                comments: content.comments
            )
            CommentComposer(
                text: text,
                draft: draft,
                isPosting: isPosting,
                canPost: canPost,
                onPost: onPost
            )
            HistoryList(title: text.history, events: content.history)
            VStack(alignment: .leading, spacing: Padding.xxs) {
                Text(content.assignees).font(.pmCallout)
                Text(text.agentsNeverAssign)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
            }
        }
    }
}

private struct DescriptionSection: View {
    let title: String
    let emptyText: String
    let content: [MarkdownBlock]?

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            Text(title).font(.pmHeadline)
            if let content {
                MarkdownView(blocks: content)
            } else {
                Text(emptyText)
                    .font(.pmBody)
                    .foregroundStyle(Palette.ink2)
            }
        }
    }
}

private struct CommentsSection: View {
    let text: BoardText
    let comments: [IssueCommentContent]

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            HStack(spacing: Padding.xs) {
                Text(text.commentsTitle).font(.pmHeadline)
                Text(comments.count, format: .number)
                    .font(.pmCallout)
                    .foregroundStyle(Palette.ink2)
            }
            if comments.isEmpty {
                Text(text.noComments)
                    .font(.pmBody)
                    .foregroundStyle(Palette.ink2)
            } else {
                VStack(spacing: Padding.m) {
                    ForEach(comments) { comment in
                        if comment.id != comments.first?.id { Divider() }
                        CommentRow(comment: comment)
                    }
                }
            }
        }
    }
}

private struct CommentRow: View {
    let comment: IssueCommentContent

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.xxs) {
            HStack(spacing: Padding.xs) {
                Text(comment.author).font(.pmHeadline)
                if let role = comment.agentRole {
                    AgentBadge(role: role)
                }
                Spacer(minLength: 0)
                Text(comment.date)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
            }
            MarkdownView(blocks: comment.body)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CommentComposer: View {
    // NSTextView's default lineFragmentPadding; aligns the placeholder.
    private static let textInset: CGFloat = 5

    let text: BoardText
    let draft: Binding<String>
    let isPosting: Bool
    let canPost: Bool
    let onPost: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            TextEditor(text: draft)
                .font(.pmBody)
                .scrollContentBackground(.hidden)
                .padding(Padding.xxs)
                .frame(minHeight: 72)
                .overlay(alignment: .topLeading) {
                    if draft.wrappedValue.isEmpty {
                        Text(text.commentPlaceholder)
                            .font(.pmBody)
                            .foregroundStyle(Palette.ink2)
                            .padding(.horizontal, Padding.xxs + Self.textInset)
                            .padding(.vertical, Padding.xxs)
                            .allowsHitTesting(false)
                    }
                }
                .background(Palette.controlBackground)
                .clipShape(RoundedRectangle(cornerRadius: Radius.control))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.control)
                        .stroke(Palette.separator)
                }
            HStack(spacing: Padding.xs) {
                Text(text.commentFootnote)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isPosting {
                    ProgressView().controlSize(.small)
                }
                Button(text.commentButton, action: onPost)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canPost)
            }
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

#Preview("Stacked") {
    IssueInspectorView(viewModel: BoardPreviewSupport.groupedViewModel())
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
