import SwiftUI

public struct LogView<ViewModel: AgentsViewModel>: View {
    @Bindable private var viewModel: ViewModel

    public init(viewModel: ViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            if let row = viewModel.selectedRow {
                LogHeader(viewModel: viewModel, row: row)
                Divider()
                if viewModel.logLines.isEmpty {
                    Text(viewModel.noLogTitle)
                        .font(.pmCallout)
                        .foregroundStyle(Palette.ink2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    LogLines(lines: viewModel.logLines)
                }
            } else {
                Text(viewModel.noSelectionTitle)
                    .font(.pmCallout)
                    .foregroundStyle(Palette.ink2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Palette.contentBackground)
    }
}

private struct LogHeader<ViewModel: AgentsViewModel>: View {
    @Bindable var viewModel: ViewModel
    let row: AgentRowModel

    var body: some View {
        HStack(alignment: .top, spacing: Padding.s) {
            VStack(alignment: .leading, spacing: Padding.xxs) {
                Label(row.title, image: row.role.glyph.assetName)
                    .font(.pmCallout.weight(.semibold))
                    .foregroundStyle(row.role.color)
                if let path = viewModel.selectedPath {
                    Text(path)
                        .font(.pmRef)
                        .foregroundStyle(Palette.ink2)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: Padding.s)
            if viewModel.canDiscard {
                Button {
                    viewModel.requestDiscard()
                } label: {
                    Text(viewModel.discardTitle)
                }
            }
            if viewModel.canStop {
                Button {
                    Task { await viewModel.stop() }
                } label: {
                    Label(viewModel.stopTitle, image: "Glyph/stop")
                }
            }
        }
        .padding(Padding.s)
        .confirmationDialog(
            viewModel.discardConfirmTitle,
            isPresented: $viewModel.isDiscardConfirmationShown,
            titleVisibility: .visible
        ) {
            Button(viewModel.discardTitle, role: .destructive) {
                Task { await viewModel.discard() }
            }
            Button(viewModel.cancelTitle, role: .cancel) {}
        } message: {
            Text(viewModel.discardConfirmMessage)
        }
        .alert(
            viewModel.errorTitle,
            isPresented: $viewModel.isErrorShown
        ) {
            Button(viewModel.dismissTitle) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}

private struct LogLines: View {
    let lines: [LogLineModel]

    var body: some View {
        List(lines) { line in
            HStack(alignment: .firstTextBaseline, spacing: Padding.s) {
                Text(line.time)
                    .foregroundStyle(Palette.ink2)
                Text(line.label)
                    .foregroundStyle(labelColor(line.kind))
                Text(line.text)
                    .foregroundStyle(textColor(line.kind))
                    .textSelection(.enabled)
            }
            .font(.pmLog)
            .listRowBackground(line.kind == .error ? Palette.failSoft : nil)
        }
        .listStyle(.plain)
        // Stays on the newest line until the user scrolls up.
        .defaultScrollAnchor(.bottom)
    }

    private func labelColor(_ kind: LogKind) -> Color {
        switch kind {
        case .toolResult: Palette.ok
        case .error: Palette.fail
        default: Palette.ink2
        }
    }

    private func textColor(_ kind: LogKind) -> Color {
        switch kind {
        case .tool: Color.accentColor
        case .error: Palette.fail
        default: Palette.ink
        }
    }
}

private func demoViewModel(
    selected: UInt8?,
    canDiscard: Bool = false
) -> MockAgentsViewModel {
    MockAgentsViewModel(
        workspace: DemoData.workspace(),
        repository: DemoData.fieldnote,
        selectedRunID: selected.map(DemoData.uuid),
        canDiscard: canDiscard
    )
}

#Preview("No selection") {
    LogView(viewModel: demoViewModel(selected: nil))
        .frame(width: 640, height: 400)
}

#Preview("Running") {
    LogView(viewModel: demoViewModel(selected: 9))
        .frame(width: 640, height: 400)
}

#Preview("Needs you, errors") {
    LogView(viewModel: demoViewModel(selected: 5, canDiscard: true))
        .frame(width: 640, height: 400)
}

#Preview("Dark") {
    LogView(viewModel: demoViewModel(selected: 5))
        .frame(width: 640, height: 400)
        .preferredColorScheme(.dark)
}
