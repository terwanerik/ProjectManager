import SwiftUI

public struct ActionsView<ViewModel: ActionsViewModel>: View {
    @State private var viewModel: ViewModel

    public init(viewModel: ViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        @Bindable var viewModel = viewModel
        VStack(spacing: 0) {
            RunsTable(viewModel: viewModel)
            Form {
                RunnerSection(viewModel: viewModel)
                OptionsSection(viewModel: viewModel)
                VerificationSection(viewModel: viewModel)
                WorkflowsSection(viewModel: viewModel)
            }
            .formStyle(.grouped)
        }
        .background(Palette.contentBackground)
        .navigationTitle(viewModel.title)
        .navigationSubtitle(viewModel.subtitle)
        .task { await viewModel.refresh() }
        .alert(
            viewModel.errorMessage ?? "",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {}
    }
}

private struct RunsTable<ViewModel: ActionsViewModel>: View {
    let viewModel: ViewModel

    var body: some View {
        if viewModel.runs.isEmpty {
            ContentUnavailableView {
                Label(
                    viewModel.emptyRunsTitle,
                    image: GlyphName.actions.assetName
                )
            }
        } else {
            Table(viewModel.runs) {
                TableColumn(viewModel.workflowColumn) { row in
                    Text(row.workflow).font(.pmHeadline)
                }
                TableColumn(viewModel.roleColumn) { row in
                    if let role = row.role {
                        AgentBadge(role: role)
                    } else if let text = row.roleText {
                        Text(text)
                            .font(.pmCallout.weight(.semibold))
                            .foregroundStyle(Palette.ink2)
                    }
                }
                TableColumn(viewModel.referenceColumn) { row in
                    Text(row.reference)
                        .font(.pmRef)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                TableColumn(viewModel.statusColumn) { row in
                    RunStatusLabel(row: row)
                }
                TableColumn(viewModel.startedColumn) { row in
                    Text(row.started)
                        .font(.pmCallout)
                        .foregroundStyle(Palette.ink2)
                }
            }
        }
    }
}

private struct RunStatusLabel: View {
    let row: ActionsRunRow

    var body: some View {
        HStack(spacing: Padding.xxs) {
            Glyph(row.status.glyph)
            Text(row.statusText)
        }
        .font(.pmCallout.weight(.semibold))
        .foregroundStyle(row.status.color)
        .accessibilityElement(children: .combine)
    }
}

private struct RunnerSection<ViewModel: ActionsViewModel>: View {
    @Bindable var viewModel: ViewModel

    var body: some View {
        Section(viewModel.runnerHeader) {
            if viewModel.isPrivateRepository {
                controls
            } else {
                Text(viewModel.publicRepositoryNote)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        Toggle(
            viewModel.runnerEnabledTitle,
            isOn: $viewModel.runnerEnabled
        )
        if viewModel.runnerEnabled {
            LabeledContent(viewModel.runnerLabel) {
                HStack(spacing: Padding.xs) {
                    if let progress = viewModel.runnerProgressText {
                        ProgressView().controlSize(.small)
                        Text(progress).foregroundStyle(Palette.ink2)
                    } else {
                        Text(viewModel.runnerStatusText)
                            .foregroundStyle(viewModel.runnerState.color)
                    }
                }
            }
            HStack(spacing: Padding.xs) {
                if viewModel.showsStart {
                    Button(viewModel.startTitle) {
                        Task { await viewModel.startRunner() }
                    }
                }
                if viewModel.showsRestart {
                    Button(viewModel.restartTitle) {
                        Task { await viewModel.restartRunner() }
                    }
                }
            }
            .disabled(viewModel.isWorking)
        }
    }
}

private struct OptionsSection<ViewModel: ActionsViewModel>: View {
    @Bindable var viewModel: ViewModel

    var body: some View {
        Section(viewModel.optionsHeader) {
            Toggle(
                viewModel.autoPublishTitle,
                isOn: $viewModel.autoPublish
            )
            Toggle(
                viewModel.requireApprovalTitle,
                isOn: $viewModel.requireWorkflowApproval
            )
        }
    }
}

private struct VerificationSection<ViewModel: ActionsViewModel>: View {
    @Bindable var viewModel: ViewModel

    var body: some View {
        Section(viewModel.verificationHeader) {
            LabeledContent(viewModel.buildCommandTitle) {
                TextField(
                    viewModel.buildCommandTitle,
                    text: $viewModel.buildCommand,
                    prompt: Text(viewModel.commandPlaceholder)
                )
                .font(.pmRef)
                .labelsHidden()
            }
            LabeledContent(viewModel.testCommandTitle) {
                TextField(
                    viewModel.testCommandTitle,
                    text: $viewModel.testCommand,
                    prompt: Text(viewModel.commandPlaceholder)
                )
                .font(.pmRef)
                .labelsHidden()
            }
            LabeledContent(viewModel.publishCommandTitle) {
                TextField(
                    viewModel.publishCommandTitle,
                    text: $viewModel.publishCommand,
                    prompt: Text(viewModel.commandPlaceholder)
                )
                .font(.pmRef)
                .labelsHidden()
            }
            Text(viewModel.publishCommandHint)
                .font(.pmCaption)
                .foregroundStyle(Palette.ink2)
            HStack(spacing: Padding.xs) {
                Button(viewModel.detectTitle) {
                    Task { await viewModel.detectCommands() }
                }
                Button(viewModel.installWorkflowsTitle) {
                    Task { await viewModel.installWorkflows() }
                }
                if let url = viewModel.workflowsPullRequestURL {
                    Link(viewModel.openPullRequestTitle, destination: url)
                }
            }
            .disabled(!viewModel.canInstallWorkflows)
            Text(viewModel.workflowsHint)
                .font(.pmCaption)
                .foregroundStyle(Palette.ink2)
        }
    }
}

private struct WorkflowsSection<ViewModel: ActionsViewModel>: View {
    let viewModel: ViewModel

    var body: some View {
        Section(viewModel.workflowsHeader) {
            ForEach(viewModel.workflows) { file in
                LabeledContent {
                    if file.isManaged {
                        Text(viewModel.managedLabel)
                            .font(.pmCaption)
                            .foregroundStyle(Palette.ink2)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(file.name).font(.pmHeadline)
                        Text(file.path)
                            .font(.pmRef)
                            .foregroundStyle(Palette.ink2)
                    }
                }
            }
        }
    }
}

extension ActionsRunStatus {
    public var glyph: GlyphName {
        switch self {
        case .queued: .pause
        case .running: .actions
        case .succeeded: .check
        case .failed: .cross
        case .cancelled: .stop
        case .skipped: .chevrons
        }
    }

    public var color: Color {
        switch self {
        case .succeeded: Palette.ok
        case .failed: Palette.fail
        case .running: Palette.attention
        case .queued, .cancelled, .skipped: Palette.ink2
        }
    }
}

extension RunnerState {
    public var color: Color {
        switch self {
        case .idle, .busy: Palette.ok
        case .failed: Palette.fail
        case .notInstalled, .offline: Palette.ink2
        }
    }
}

// MARK: Previews

@MainActor
private func sample(
    runnerState: RunnerState = .idle
) -> MockActionsViewModel {
    let model = MockActionsViewModel(
        workspace: DemoData.workspace(),
        repository: DemoData.tabBook,
        now: DemoData.now
    )
    model.runnerState = runnerState
    model.isPrivateRepository = true
    model.buildCommand = "xcodebuild -project 'TabBook.xcodeproj' "
        + "-scheme 'TabBook' -destination 'platform=macOS' -quiet build"
    model.testCommand = "xcodebuild -project 'TabBook.xcodeproj' "
        + "-scheme 'TabBook' -destination 'platform=macOS' -quiet test"
    return model
}

#Preview("Empty, light") {
    ActionsView(viewModel: MockActionsViewModel())
        .preferredColorScheme(.light)
        .shottyLayout(.screen)
}

#Preview("Typical, light") {
    ActionsView(viewModel: sample())
        .preferredColorScheme(.light)
        .shottyLayout(.screen)
}

@MainActor
private func longStrings() -> MockActionsViewModel {
    let model = sample(
        runnerState: .failed(
            message: "The runner stopped too many times and could not "
                + "be started again, check the diagnostic logs"
        )
    )
    model.buildCommand = "xcodebuild -project 'TabBook.xcodeproj' "
        + "-scheme 'TabBook' -destination 'platform=macOS,arch=arm64' "
        + "-derivedDataPath build/DerivedData -resultBundlePath "
        + "build/Results.xcresult -quiet -skipPackagePluginValidation build"
    model.workflows = [
        WorkflowFile(
            path: ".github/workflows/a-very-long-workflow-file-name.yml",
            name: "A very long workflow name that keeps going and going",
            isManaged: false
        )
    ]
    model.runs = model.runs.map {
        ActionsRunRow(
            id: $0.id,
            workflow: $0.workflow,
            role: $0.role,
            reference: "issue/138-an-extremely-long-branch-name-for-album-art "
                + "· #58",
            status: $0.status,
            statusText: $0.statusText,
            started: $0.started
        )
    }
    return model
}

#Preview("Long strings, light") {
    ActionsView(viewModel: longStrings())
        .preferredColorScheme(.light)
        .shottyLayout(.screen)
}

#Preview("Typical, dark") {
    ActionsView(viewModel: sample(runnerState: .busy(job: "Test · #58")))
        .preferredColorScheme(.dark)
        .shottyLayout(.screen)
}

#Preview("Workflows PR opened, light") {
    let model = sample()
    model.workflowsPullRequestURL = URL(
        string: "https://github.com/example/app/pull/12"
    )
    return ActionsView(viewModel: model)
        .preferredColorScheme(.light)
        .shottyLayout(.screen)
}

#Preview("Public repository, light") {
    let model = sample()
    model.isPrivateRepository = false
    return ActionsView(viewModel: model)
        .preferredColorScheme(.light)
        .shottyLayout(.screen)
}
