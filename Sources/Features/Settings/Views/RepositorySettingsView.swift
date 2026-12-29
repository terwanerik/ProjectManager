import SwiftUI
import UniformTypeIdentifiers

public struct RepositorySettingsView<
    Model: RepositorySettingsViewModel
>: View {
    @State private var viewModel: Model
    @Environment(\.openURL) private var openURL

    public init(viewModel: Model) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        @Bindable var viewModel = viewModel
        Form {
            Section {
                LabeledContent(viewModel.text.localFolder) {
                    HStack(spacing: Padding.xs) {
                        Text(viewModel.localFolderText)
                            .foregroundStyle(
                                viewModel.settings.localPath == nil
                                    ? Palette.ink2 : Palette.ink
                            )
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button(viewModel.text.chooseFolder) {
                            viewModel.chooseFolder()
                        }
                    }
                }
            }
            ModelsSection(viewModel: viewModel)
            Section(viewModel.text.pipeline) {
                Picker(
                    viewModel.text.pollInterval,
                    selection: $viewModel.settings.pollInterval
                ) {
                    ForEach(viewModel.pollOptions) {
                        Text($0.title).tag($0.value)
                    }
                }
                Stepper(
                    viewModel.text.attemptLimit
                        + ": \(viewModel.settings.attemptLimit)",
                    value: $viewModel.settings.attemptLimit,
                    in: viewModel.attemptRange
                )
                Picker(
                    viewModel.text.timeLimit,
                    selection: $viewModel.settings.timeLimitMinutes
                ) {
                    ForEach(viewModel.timeLimitOptions) {
                        Text($0.title).tag($0.value)
                    }
                }
            }
            BuildAndTestSection(viewModel: viewModel)
            SafetySection(viewModel: viewModel)
            Section(viewModel.text.memory) {
                LabeledContent(viewModel.text.memoryNotes) {
                    HStack(spacing: Padding.xs) {
                        Button(viewModel.text.reveal) {
                            openURL(viewModel.revealMemory())
                        }
                        Button(viewModel.text.delete, role: .destructive) {
                            viewModel.isConfirmingMemoryDelete = true
                        }
                    }
                }
                Toggle(
                    viewModel.text.pause,
                    isOn: $viewModel.settings.isPaused
                )
            }
            if let message = viewModel.errorMessage {
                Text(message)
                    .font(.pmCallout)
                    .foregroundStyle(Palette.fail)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(viewModel.title)
        .navigationSubtitle(viewModel.subtitle)
        .onChange(of: viewModel.settings) {
            Task { await viewModel.save() }
        }
        .fileImporter(
            isPresented: $viewModel.isFolderPickerPresented,
            allowedContentTypes: [.folder]
        ) { result in
            switch result {
            case .success(let url):
                Task { await viewModel.setLocalFolder(url) }
            case .failure(let error):
                viewModel.folderPickerFailed(error)
            }
        }
        .confirmationDialog(
            viewModel.text.deleteConfirmation,
            isPresented: $viewModel.isConfirmingMemoryDelete
        ) {
            Button(viewModel.text.delete, role: .destructive) {
                viewModel.deleteMemory()
            }
        }
    }
}

private struct ModelsSection<Model: RepositorySettingsViewModel>: View {
    private let viewModel: Model

    init(viewModel: Model) {
        self.viewModel = viewModel
    }

    var body: some View {
        Section(viewModel.text.models) {
            ForEach(AgentRole.allCases, id: \.self) { role in
                ModelRow(viewModel: viewModel, role: role)
            }
        }
    }
}

private struct ModelRow<Model: RepositorySettingsViewModel>: View {
    private let viewModel: Model
    private let role: AgentRole

    init(
        viewModel: Model,
        role: AgentRole
    ) {
        self.viewModel = viewModel
        self.role = role
    }

    var body: some View {
        LabeledContent {
            HStack(spacing: Padding.xs) {
                Picker(
                    viewModel.text.modelLabel,
                    selection: Binding(
                        get: { viewModel.settings.model(for: role) },
                        set: { viewModel.settings.models[role] = $0 }
                    )
                ) {
                    ForEach(viewModel.modelGroups) { group in
                        Section(group.title) {
                            ForEach(group.choices, id: \.self) {
                                Text($0.displayName).tag($0)
                            }
                        }
                    }
                }
                .labelsHidden()
                .accessibilityLabel(
                    role.name + " " + viewModel.text.modelLabel
                )
                Picker(
                    viewModel.text.effortLabel,
                    selection: Binding(
                        get: { viewModel.effort(for: role) },
                        set: { viewModel.setEffort($0, for: role) }
                    )
                ) {
                    ForEach(viewModel.effortLevels, id: \.self) {
                        Text($0.displayName).tag($0)
                    }
                }
                .labelsHidden()
                .accessibilityLabel(
                    role.name + " " + viewModel.text.effortLabel
                )
            }
            .fixedSize()
        } label: {
            AgentBadge(role: role)
        }
    }
}

private struct SafetySection<Model: RepositorySettingsViewModel>: View {
    private let viewModel: Model

    init(viewModel: Model) {
        self.viewModel = viewModel
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        Section(viewModel.text.safety) {
            Picker(selection: $viewModel.allowsListedOnly) {
                Text(viewModel.text.collaborators).tag(false)
                Text(viewModel.text.listedUsers).tag(true)
            } label: {
                VStack(alignment: .leading) {
                    Text(viewModel.text.allowedUsers)
                    Text(viewModel.text.allowedUsersHint)
                        .font(.pmCaption)
                        .foregroundStyle(Palette.ink2)
                }
            }
            if viewModel.allowsListedOnly {
                TextField(
                    viewModel.text.listedUsers,
                    text: $viewModel.allowedUsersText,
                    prompt: Text(viewModel.text.listedUsersPlaceholder)
                )
                .onSubmit { Task { await viewModel.save() } }
            }
        }
    }
}

private struct BuildAndTestSection<
    Model: RepositorySettingsViewModel
>: View {
    private let viewModel: Model

    init(viewModel: Model) {
        self.viewModel = viewModel
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        Section(viewModel.text.buildAndTest) {
            TextField(
                viewModel.text.buildCommand,
                text: $viewModel.buildCommandText
            )
            .onSubmit { Task { await viewModel.save() } }
            TextField(
                viewModel.text.testCommand,
                text: $viewModel.testCommandText
            )
            .onSubmit { Task { await viewModel.save() } }
            HStack {
                Text(viewModel.text.buildAndTestHint)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
                Spacer()
                Button(viewModel.text.detect) {
                    Task { await viewModel.detectCommands() }
                }
            }
        }
    }
}

private func previewModel(
    paused: Bool = false,
    listed: Bool = false,
    subtitle: String = "northwind-labs/Fieldnote"
) -> MockRepositorySettingsViewModel {
    var settings = RepositorySettings.defaults(for: DemoData.fieldnote.id)
    settings.isPaused = paused
    if listed {
        settings.efforts = [.coordinator: .xhigh, .code: .high]
    }
    let model = MockRepositorySettingsViewModel(
        settings: settings,
        subtitle: subtitle
    )
    model.allowsListedOnly = listed
    model.allowedUsersText = listed ? "sam-rivera, ada, grace" : ""
    model.buildCommandText = listed ? "xcodebuild -scheme App build" : ""
    model.testCommandText = listed ? "xcodebuild -scheme App test" : ""
    return model
}

#Preview("Empty") {
    NavigationStack {
        RepositorySettingsView(viewModel: previewModel())
    }
    .shottyLayout(.screen)
}

#Preview("Typical") {
    NavigationStack {
        RepositorySettingsView(
            viewModel: previewModel(paused: true, listed: true)
        )
    }
    .shottyLayout(.screen)
}

#Preview("Long strings") {
    NavigationStack {
        RepositorySettingsView(
            viewModel: previewModel(
                listed: true,
                subtitle: "an-organisation-with-a-long-name/"
                    + "a-repository-with-an-even-longer-name"
            )
        )
    }
    .shottyLayout(.screen)
}

#Preview("Dark") {
    NavigationStack {
        RepositorySettingsView(viewModel: previewModel(listed: true))
    }
    .preferredColorScheme(.dark)
    .shottyLayout(.screen)
}
