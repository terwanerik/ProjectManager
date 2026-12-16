import SwiftUI

public struct CoordinatorView<Model: CoordinatorViewModel>: View {
    @State private var viewModel: Model

    public init(viewModel: Model) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        Group {
            if viewModel.isAvailable {
                Transcript(viewModel: viewModel)
                    .safeAreaInset(edge: .bottom) {
                        Composer(viewModel: viewModel)
                    }
            } else {
                ContentUnavailableView(
                    viewModel.text.unavailableTitle,
                    image: "Glyph/coordinator",
                    description: Text(viewModel.text.unavailableDescription)
                )
            }
        }
        .navigationTitle(viewModel.title)
        .navigationSubtitle(viewModel.subtitle)
        .task { await viewModel.start() }
    }
}

private struct Transcript<Model: CoordinatorViewModel>: View {
    private let viewModel: Model

    init(viewModel: Model) {
        self.viewModel = viewModel
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Padding.s) {
                ForEach(viewModel.messages) { message in
                    MessageRow(message: message)
                }
                if !viewModel.proposalLines.isEmpty {
                    ProposalCard(viewModel: viewModel)
                }
                if let error = viewModel.errorMessage {
                    Text(error)
                        .font(.pmCallout)
                        .foregroundStyle(Palette.fail)
                }
            }
            .padding(Padding.l)
        }
        .defaultScrollAnchor(.bottom)
    }
}

private struct MessageRow: View {
    private let message: CoordinatorMessage

    init(message: CoordinatorMessage) {
        self.message = message
    }

    var body: some View {
        switch message.author {
        case .you:
            Text(message.text)
                .font(.pmBody)
                .padding(.horizontal, Padding.s)
                .padding(.vertical, Padding.xs)
                .background(Palette.accentSoft, in: Capsule())
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .coordinator:
            VStack(alignment: .leading, spacing: Padding.xxs) {
                AgentBadge(role: .coordinator)
                Text(message.text)
                    .font(.pmBody)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .tool:
            Text(message.text)
                .font(.pmLog)
                .foregroundStyle(Palette.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct ProposalCard<Model: CoordinatorViewModel>: View {
    private let viewModel: Model

    init(viewModel: Model) {
        self.viewModel = viewModel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.xs) {
            Text(viewModel.text.proposalTitle)
                .font(.pmHeadline)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(viewModel.proposalLines) { line in
                    Text(prefix(line.kind) + line.text)
                        .font(.pmLog)
                        .foregroundStyle(color(line.kind))
                }
            }
            HStack(spacing: Padding.xs) {
                Button(viewModel.text.apply) {
                    Task { await viewModel.applyProposal() }
                }
                .buttonStyle(.borderedProminent)
                Button(viewModel.text.discard) {
                    Task { await viewModel.discardProposal() }
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(Padding.s)
        .frame(maxWidth: 520, alignment: .leading)
        .background(
            Palette.cardBackground,
            in: RoundedRectangle(cornerRadius: Radius.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card)
                .stroke(Palette.separator)
        )
    }

    private func prefix(_ kind: DiffLineKind) -> String {
        switch kind {
        case .added: "+ "
        case .removed: "- "
        case .unchanged: "  "
        }
    }

    private func color(_ kind: DiffLineKind) -> Color {
        switch kind {
        case .added: Palette.ok
        case .removed: Palette.fail
        case .unchanged: Palette.ink2
        }
    }
}

private struct Composer<Model: CoordinatorViewModel>: View {
    private let viewModel: Model

    init(viewModel: Model) {
        self.viewModel = viewModel
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        HStack(spacing: Padding.xs) {
            TextField(
                viewModel.text.placeholder,
                text: $viewModel.draft,
                axis: .vertical
            )
            .textFieldStyle(.plain)
            .font(.pmBody)
            .onSubmit { Task { await viewModel.send() } }
            Button {
                Task { await viewModel.send() }
            } label: {
                Image(glyph: .send)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .disabled(!viewModel.canSend)
            .accessibilityLabel(viewModel.text.send)
        }
        .padding(Padding.s)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.panel))
        .padding(.horizontal, Padding.l)
        .padding(.bottom, Padding.s)
    }
}

@MainActor
private func previewMessages(long: Bool = false) -> [CoordinatorMessage] {
    let demo = DemoData.coordinator()[DemoData.tabBook.id] ?? []
    guard long else { return demo }
    return demo + [
        CoordinatorMessage(
            id: "long",
            author: .coordinator,
            text: String(
                repeating: "A long answer that wraps over several lines. ",
                count: 12
            ),
            date: nil
        )
    ]
}

@MainActor
private func previewDiff() -> [DiffLine] {
    var changed = RepositorySettings.defaults(for: DemoData.tabBook.id)
    changed.attemptLimit = 5
    changed.models[.test] = .haiku
    return SettingsDiff.lines(
        from: AppSettings(
            repositories: [.defaults(for: DemoData.tabBook.id)]
        ),
        to: AppSettings(repositories: [changed])
    ).filter { $0.kind != .unchanged }
}

#Preview("Empty") {
    NavigationStack {
        CoordinatorView(viewModel: MockCoordinatorViewModel())
    }
    .frame(width: 1280, height: 800)
    .shottyLayout(.screen)
}

#Preview("Typical") {
    NavigationStack {
        CoordinatorView(
            viewModel: MockCoordinatorViewModel(
                messages: previewMessages(),
                proposalLines: previewDiff()
            )
        )
    }
    .frame(width: 1280, height: 800)
    .shottyLayout(.screen)
}

#Preview("Rex not running") {
    NavigationStack {
        CoordinatorView(
            viewModel: MockCoordinatorViewModel(isAvailable: false)
        )
    }
    .frame(width: 1280, height: 800)
    .shottyLayout(.screen)
}

#Preview("Long strings") {
    NavigationStack {
        CoordinatorView(
            viewModel: MockCoordinatorViewModel(
                messages: previewMessages(long: true)
            )
        )
    }
    .frame(width: 1280, height: 800)
    .shottyLayout(.screen)
}

#Preview("Dark") {
    NavigationStack {
        CoordinatorView(
            viewModel: MockCoordinatorViewModel(
                messages: previewMessages(),
                proposalLines: previewDiff()
            )
        )
    }
    .preferredColorScheme(.dark)
    .frame(width: 1280, height: 800)
    .shottyLayout(.screen)
}
