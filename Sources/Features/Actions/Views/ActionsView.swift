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
                    if let role = row.role { AgentBadge(role: role) }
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
    let viewModel: ViewModel

    var body: some View {
        Section(viewModel.runnerHeader) {
            LabeledContent(viewModel.runnerLabel) {
                Text(viewModel.runnerStatusText)
                    .foregroundStyle(viewModel.runnerState.color)
            }
            HStack(spacing: Padding.xs) {
                if viewModel.showsInstall {
                    Button(viewModel.installTitle) {
                        Task { await viewModel.installRunner() }
                    }
                }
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
    return model
}

#Preview("Empty, light") {
    ActionsView(viewModel: MockActionsViewModel())
        .preferredColorScheme(.light)
        .frame(width: 1280, height: 800)
        .shottyLayout(.screen)
}

#Preview("Typical, light") {
    ActionsView(viewModel: sample())
        .preferredColorScheme(.light)
        .frame(width: 1280, height: 800)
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
        .frame(width: 1280, height: 800)
        .shottyLayout(.screen)
}

#Preview("Typical, dark") {
    ActionsView(viewModel: sample(runnerState: .busy(job: "Test · #58")))
        .preferredColorScheme(.dark)
        .frame(width: 1280, height: 800)
        .shottyLayout(.screen)
}
