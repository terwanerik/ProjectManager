import SwiftUI

/// The one footer an issue card shows: `needs` beats `role` beats `note`.
nonisolated public enum IssueCardFooter: Sendable, Hashable {
    case needs(String)
    case role(AgentRole, running: Bool)
    case note(String)
    case none
}

nonisolated public struct IssueCardPullRequest: Sendable, Hashable {
    public let number: Int
    public let checks: CheckState

    public init(number: Int, checks: CheckState) {
        self.number = number
        self.checks = checks
    }
}

/// What an `IssueCard` shows; the ViewModel owns the text.
nonisolated public struct IssueCardContent: Sendable, Hashable, Identifiable {
    public let number: Int
    /// "#142".
    public let ref: String
    /// The issue type's label name, such as "bug".
    public let typeName: String?
    public let isReady: Bool
    public let title: String
    public let progress: RelayProgress
    public let footer: IssueCardFooter
    public let pullRequest: IssueCardPullRequest?

    public var id: Int { number }

    public init(
        number: Int,
        ref: String,
        typeName: String?,
        isReady: Bool,
        title: String,
        progress: RelayProgress,
        footer: IssueCardFooter,
        pullRequest: IssueCardPullRequest?
    ) {
        self.number = number
        self.ref = ref
        self.typeName = typeName
        self.isReady = isReady
        self.title = title
        self.progress = progress
        self.footer = footer
        self.pullRequest = pullRequest
    }
}

/// One plain GitHub issue. No glass; the board adds drag and menus.
public struct IssueCard: View {
    private let content: IssueCardContent
    private let isSelected: Bool

    public init(content: IssueCardContent, isSelected: Bool = false) {
        self.content = content
        self.isSelected = isSelected
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            HStack(spacing: Padding.xs) {
                Text(content.ref)
                    .font(.pmRef)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: Padding.xs)
                ViewThatFits(in: .horizontal) {
                    chips(showReady: true)
                    chips(showReady: false)
                    EmptyView()
                }
                .lineLimit(1)
            }
            Text(content.title)
                .font(.pmHeadline)
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            RelayTrack(progress: content.progress)
            FooterRow(
                footer: content.footer,
                pullRequest: content.pullRequest
            )
        }
        .padding(Padding.s)
        .background(
            Palette.cardBackground,
            in: RoundedRectangle(cornerRadius: Radius.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card)
                .stroke(
                    isSelected ? Color.accentColor : Palette.separator,
                    lineWidth: isSelected ? 2 : 1
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func chips(showReady: Bool) -> some View {
        HStack(spacing: Padding.xs) {
            if let typeName = content.typeName {
                LabelChip(typeName)
            }
            if showReady && content.isReady {
                LabelChip(
                    IssueLabel.ready,
                    glyph: .check,
                    tint: Palette.ok
                )
            }
        }
    }
}

private struct FooterRow: View {
    let footer: IssueCardFooter
    let pullRequest: IssueCardPullRequest?

    var body: some View {
        if footer != .none || pullRequest != nil {
            HStack(spacing: Padding.xs) {
                footerView
                Spacer(minLength: 0)
                if let pullRequest {
                    PullRequestRef(pullRequest: pullRequest)
                }
            }
        }
    }

    @ViewBuilder
    private var footerView: some View {
        switch footer {
        case .needs(let text):
            HStack(spacing: Padding.xxs) {
                Glyph(.question)
                Text(text)
            }
            .font(.pmCallout.weight(.semibold))
            .foregroundStyle(Palette.attention)
        case .role(let role, let running):
            AgentBadge(role: role, running: running)
        case .note(let text):
            Text(text)
                .font(.pmCallout)
                .foregroundStyle(Palette.ink2)
        case .none:
            EmptyView()
        }
    }
}

private struct PullRequestRef: View {
    let pullRequest: IssueCardPullRequest

    var body: some View {
        HStack(spacing: Padding.xxs) {
            Glyph(.pr)
            Text("#\(pullRequest.number)")
            switch pullRequest.checks {
            case .passing: Glyph(.check)
            case .failing: Glyph(.cross)
            case .pending, .none: EmptyView()
            }
        }
        .font(.pmRef)
        .foregroundStyle(color)
    }

    private var color: Color {
        switch pullRequest.checks {
        case .passing: Palette.ok
        case .failing: Palette.fail
        case .pending, .none: Palette.ink2
        }
    }
}

private func sample(
    _ number: Int,
    _ title: String,
    progress: RelayProgress = RelayProgress(),
    footer: IssueCardFooter = .none,
    pullRequest: IssueCardPullRequest? = nil,
    typeName: String? = "bug"
) -> IssueCardContent {
    IssueCardContent(
        number: number,
        ref: "#\(number)",
        typeName: typeName,
        isReady: true,
        title: title,
        progress: progress,
        footer: footer,
        pullRequest: pullRequest
    )
}

private let running = RelayProgress(
    states: [.triage: .done, .code: .running]
)
private let blocked = RelayProgress(
    states: [.triage: .done, .code: .blocked]
)

private struct Samples: View {
    var body: some View {
        VStack(spacing: Padding.xs) {
            IssueCard(
                content: sample(
                    142,
                    "Cursor jumps after paste in long notes",
                    progress: running,
                    footer: .role(.build, running: true),
                    pullRequest: IssueCardPullRequest(
                        number: 61,
                        checks: .failing
                    )
                )
            )
            IssueCard(
                content: sample(
                    143,
                    "Cursor jumps after paste in long notes",
                    progress: blocked,
                    footer: .needs("Needs your answer")
                ),
                isSelected: true
            )
            IssueCard(
                content: sample(
                    144,
                    "Sort notes by edit date",
                    footer: .note("Queued"),
                    typeName: nil
                )
            )
        }
        .frame(width: 280)
        .padding(Padding.m)
    }
}

#Preview("Cards") {
    Samples()
}

#Preview("Empty card") {
    IssueCard(
        content: IssueCardContent(
            number: 1,
            ref: "#1",
            typeName: nil,
            isReady: false,
            title: "Untitled",
            progress: RelayProgress(),
            footer: .none,
            pullRequest: nil
        )
    )
    .frame(width: 280)
    .padding(Padding.m)
}

#Preview("Long strings") {
    IssueCard(
        content: sample(
            9_999,
            String(repeating: "A very long issue title that wraps. ", count: 4),
            footer: .note(String(repeating: "A long note. ", count: 5)),
            pullRequest: IssueCardPullRequest(number: 1_234, checks: .passing),
            typeName: "documentation"
        )
    )
    .frame(width: 280)
    .padding(Padding.m)
}

#Preview("Cards, dark") {
    Samples()
        .background(Palette.windowBackground)
        .preferredColorScheme(.dark)
}
