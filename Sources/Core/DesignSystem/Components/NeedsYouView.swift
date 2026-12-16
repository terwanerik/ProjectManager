import SwiftUI

/// What a `NeedsYouView` shows; the ViewModel owns the text.
nonisolated public struct NeedsYouContent: Sendable, Hashable {
    public let title: String
    public let prompt: String
    /// Empty for approvals.
    public let options: [String]
    public let primaryTitle: String
    public let secondaryTitle: String
    public let isApproval: Bool

    public init(
        title: String,
        prompt: String,
        options: [String],
        primaryTitle: String,
        secondaryTitle: String,
        isApproval: Bool
    ) {
        self.title = title
        self.prompt = prompt
        self.options = options
        self.primaryTitle = primaryTitle
        self.secondaryTitle = secondaryTitle
        self.isApproval = isApproval
    }
}

/// The only attention-tinted block: a blocked question or an approval.
public struct NeedsYouView: View {
    private let content: NeedsYouContent
    private let selection: Binding<String?>
    private let onPrimary: () -> Void
    private let onSecondary: () -> Void

    public init(
        content: NeedsYouContent,
        selection: Binding<String?>,
        onPrimary: @escaping () -> Void,
        onSecondary: @escaping () -> Void
    ) {
        self.content = content
        self.selection = selection
        self.onPrimary = onPrimary
        self.onSecondary = onSecondary
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            HStack(spacing: Padding.xxs) {
                Glyph(.question)
                Text(content.title)
            }
            .font(.pmHeadline)
            .foregroundStyle(Palette.attention)
            Text(content.prompt)
                .font(.pmBody)
                .foregroundStyle(Palette.ink)
            if !content.options.isEmpty {
                Picker(content.title, selection: effectiveSelection) {
                    ForEach(content.options, id: \.self) { option in
                        Text(option).tag(Optional(option))
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
            }
            HStack(spacing: Padding.xs) {
                Button(content.primaryTitle, action: onPrimary)
                    .buttonStyle(.borderedProminent)
                Button(content.secondaryTitle, action: onSecondary)
                    .buttonStyle(.bordered)
            }
        }
        .padding(Padding.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Palette.attentionSoft,
            in: RoundedRectangle(cornerRadius: Radius.card)
        )
    }

    /// The first option counts as chosen until the user picks another.
    private var effectiveSelection: Binding<String?> {
        Binding(
            get: { selection.wrappedValue ?? content.options.first },
            set: { selection.wrappedValue = $0 }
        )
    }
}

private let answerSample = NeedsYouContent(
    title: "Code has a question",
    prompt: "Fixing the drift changes the saved tempo format. "
        + "Which do you want?",
    options: [
        "Migrate saved tempos (recommended)",
        "Keep the format and round on read"
    ],
    primaryTitle: "Send answer",
    secondaryTitle: "Reply on GitHub",
    isApproval: false
)

private let approvalSample = NeedsYouContent(
    title: "Build needs your approval",
    prompt: "Pull request #61 changes a workflow file.",
    options: [],
    primaryTitle: "Approve",
    secondaryTitle: "Reject",
    isApproval: true
)

private let longSample = NeedsYouContent(
    title: "Code has a very long question about the saved format",
    prompt: String(
        repeating: "Which of these two options do you want? ",
        count: 6
    ),
    options: [
        String(repeating: "A very long first option ", count: 4),
        "Short"
    ],
    primaryTitle: "Send answer",
    secondaryTitle: "Reply on GitHub",
    isApproval: false
)

#Preview("Answer") {
    NeedsYouView(
        content: answerSample,
        selection: .constant(nil),
        onPrimary: {},
        onSecondary: {}
    )
    .frame(width: 320)
    .padding(Padding.m)
}

#Preview("Approval") {
    NeedsYouView(
        content: approvalSample,
        selection: .constant(nil),
        onPrimary: {},
        onSecondary: {}
    )
    .frame(width: 320)
    .padding(Padding.m)
}

#Preview("Long strings") {
    NeedsYouView(
        content: longSample,
        selection: .constant(nil),
        onPrimary: {},
        onSecondary: {}
    )
    .frame(width: 320)
    .padding(Padding.m)
}

#Preview("Answer, dark") {
    NeedsYouView(
        content: answerSample,
        selection: .constant(nil),
        onPrimary: {},
        onSecondary: {}
    )
    .frame(width: 320)
    .padding(Padding.m)
    .background(Palette.windowBackground)
    .preferredColorScheme(.dark)
}
