import SwiftUI

public struct SetupView<Model: SetupViewModel>: View {
    @State private var viewModel: Model
    private let onContinue: () -> Void

    public init(viewModel: Model, onContinue: @escaping () -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.onContinue = onContinue
    }

    public var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Text(viewModel.text.intro)
                        .font(.pmBody)
                    if viewModel.hasRun {
                        Text(viewModel.summary)
                            .font(.pmHeadline)
                    }
                }
                SetupSection(
                    title: viewModel.text.requiredHeader,
                    checks: viewModel.requiredChecks,
                    text: viewModel.text
                )
                SetupSection(
                    title: viewModel.text.optionalHeader,
                    checks: viewModel.optionalChecks,
                    text: viewModel.text
                )
            }
            .formStyle(.grouped)
            Divider()
            HStack(spacing: Padding.xs) {
                if viewModel.isChecking { ProgressView().controlSize(.small) }
                Spacer()
                Button(viewModel.text.checkAgain) {
                    Task { await viewModel.runChecks() }
                }
                .disabled(viewModel.isChecking)
                Button(viewModel.continueTitle) {
                    Task {
                        await viewModel.markCompleted()
                        onContinue()
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(Padding.m)
        }
        .navigationTitle(viewModel.text.windowTitle)
        .frame(minWidth: 520, minHeight: 480)
        .task { await viewModel.runChecks() }
    }
}

private struct SetupSection: View {
    let title: String
    let checks: [SetupCheck]
    let text: SetupText

    var body: some View {
        if !checks.isEmpty {
            Section(title) {
                ForEach(checks) { check in
                    SetupRow(check: check, text: text)
                }
            }
        }
    }
}

private struct SetupRow: View {
    let check: SetupCheck
    let text: SetupText

    var body: some View {
        HStack(alignment: .top, spacing: Padding.s) {
            Image(glyph: glyph)
                .foregroundStyle(color)
                .frame(width: 16, height: 16)
            VStack(alignment: .leading, spacing: Padding.xxs) {
                Text(check.title).font(.pmHeadline)
                Text(check.purpose)
                    .font(.pmCaption)
                    .foregroundStyle(Palette.ink2)
                if let detail {
                    Text(detail).font(.pmCaption)
                }
                if let fix = check.fix {
                    SetupFixView(fix: fix, text: text)
                }
            }
        }
        .padding(.vertical, Padding.xxs)
        .accessibilityElement(children: .combine)
    }

    private var glyph: GlyphName {
        switch check.status {
        case .ok: .check
        case .missing: .cross
        case .warning, .notApplicable: .question
        }
    }

    private var color: Color {
        switch check.status {
        case .ok: Palette.ok
        case .missing: Palette.fail
        case .warning, .notApplicable: Palette.attention
        }
    }

    private var detail: String? {
        switch check.status {
        case .ok(let detail), .warning(let detail), .missing(let detail):
            detail
        case .notApplicable:
            nil
        }
    }
}

private struct SetupFixView: View {
    let fix: SetupFix
    let text: SetupText

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.xxs) {
            Text(text.howToFix)
                .font(.pmCaption)
                .foregroundStyle(Palette.ink2)
            ForEach(fix.steps, id: \.self) { step in
                Text(step).font(.pmBody)
            }
            if !fix.commands.isEmpty {
                Text(text.copyCommand).font(.pmCaption)
                ForEach(fix.commands, id: \.self) { command in
                    Text(command)
                        .font(.pmRef)
                        .textSelection(.enabled)
                        .padding(Padding.xs)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            Palette.controlBackground,
                            in: RoundedRectangle(cornerRadius: Radius.control)
                        )
                }
            }
            if let url = fix.learnMoreURL {
                Link(text.learnMore, destination: url)
                    .font(.pmCaption)
            }
        }
    }
}

#Preview("All ready") {
    SetupView(
        viewModel: MockSetupViewModel(checks: SetupSamples.allReady)
    ) {}
    .shottyLayout(.screen)
}

#Preview("Fresh Mac") {
    SetupView(
        viewModel: MockSetupViewModel(checks: SetupSamples.freshMac)
    ) {}
    .shottyLayout(.screen)
}

#Preview("Long strings") {
    SetupView(
        viewModel: MockSetupViewModel(checks: SetupSamples.longStrings)
    ) {}
    .shottyLayout(.screen)
}

#Preview("Fresh Mac, dark") {
    SetupView(
        viewModel: MockSetupViewModel(checks: SetupSamples.freshMac)
    ) {}
    .preferredColorScheme(.dark)
    .shottyLayout(.screen)
}
