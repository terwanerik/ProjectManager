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

/// The group an issue is stacked in.
nonisolated public struct IssueCardStack: Sendable, Hashable {
    public let id: UUID
    /// "auth 2/3 · on #12".
    public let chip: String
    /// The group header above the first card of a group, such as
    /// "auth · 3 issues"; nil for the other cards.
    public let header: String?

    public init(id: UUID, chip: String, header: String? = nil) {
        self.id = id
        self.chip = chip
        self.header = header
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
    public let stack: IssueCardStack?
    /// Picked for a group action.
    public let isChecked: Bool

    public var id: Int { number }

    public init(
        number: Int,
        ref: String,
        typeName: String?,
        isReady: Bool,
        title: String,
        progress: RelayProgress,
        footer: IssueCardFooter,
        pullRequest: IssueCardPullRequest?,
        stack: IssueCardStack? = nil,
        isChecked: Bool = false
    ) {
        self.number = number
        self.ref = ref
        self.typeName = typeName
        self.isReady = isReady
        self.title = title
        self.progress = progress
        self.footer = footer
        self.pullRequest = pullRequest
        self.stack = stack
        self.isChecked = isChecked
    }
}

/// The header above the cards of a group in the Todo column.
public struct StackGroupHeader: View {
    private let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        HStack(spacing: Padding.xxs) {
            Glyph(.pr)
            Text(title)
                .lineLimit(1)
        }
        .font(.pmCallout.weight(.semibold))
        .foregroundStyle(Palette.ink2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Padding.xs)
        .accessibilityAddTraits(.isHeader)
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
                if content.isChecked {
                    Glyph(.check)
                        .foregroundStyle(Color.accentColor)
                }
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
            if let stack = content.stack {
                Text(stack.chip)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
            }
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
                .strokeBorder(
                    isSelected || content.isChecked
                        ? Color.accentColor : Palette.separator,
                    lineWidth: isSelected || content.isChecked ? 2 : 1
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(
            isSelected || content.isChecked ? .isSelected : []
        )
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

private func stacked(
    _ number: Int,
    _ title: String,
    chip: String,
    header: String? = nil,
    isChecked: Bool = false
) -> IssueCardContent {
    IssueCardContent(
        number: number,
        ref: "#\(number)",
        typeName: "enhancement",
        isReady: true,
        title: title,
        progress: RelayProgress(),
        footer: .note("Queued"),
        pullRequest: nil,
        stack: IssueCardStack(id: UUID(), chip: chip, header: header),
        isChecked: isChecked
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

#Preview("Stacked and checked") {
    VStack(spacing: Padding.xs) {
        StackGroupHeader("auth · 3 issues")
        IssueCard(
            content: stacked(
                144,
                "Add the login form",
                chip: "auth 1/3",
                header: "auth · 3 issues"
            )
        )
        IssueCard(
            content: stacked(
                145,
                "Store the session in the keychain",
                chip: "auth 2/3 · on #144",
                isChecked: true
            )
        )
        IssueCard(
            content: stacked(
                146,
                String(repeating: "A very long stacked issue title. ", count: 3),
                chip: "a-very-long-group-name 3/3 · on #145"
            )
        )
    }
    .frame(width: 280)
    .padding(Padding.m)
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
