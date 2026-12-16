import SwiftUI

public struct AgentRow: View {
    private let model: AgentRowModel

    public init(model: AgentRowModel) {
        self.model = model
    }

    public var body: some View {
        HStack(alignment: .top, spacing: Padding.s) {
            Glyph(model.role.glyph)
                .foregroundStyle(model.role.color)
                .padding(Padding.xs)
                .overlay(Circle().strokeBorder(Palette.separator))
            VStack(alignment: .leading, spacing: Padding.xxs) {
                Text(model.title)
                    .font(.pmBody.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(model.summary)
                    .font(.pmCallout)
                    .foregroundStyle(Palette.ink)
                Text(model.detail)
                    .font(.pmRef)
                    .lineLimit(1)
                    .foregroundStyle(Palette.ink2)
            }
            Spacer(minLength: Padding.xs)
            HStack(spacing: Padding.xs) {
                if model.state == .running || model.state == .needsInput {
                    Elapsed(model: model)
                }
                StateIndicator(state: model.state)
            }
        }
        .padding(.vertical, Padding.xxs)
        .accessibilityElement(children: .combine)
        .accessibilityValue(model.stateLabel)
    }
}

private struct Elapsed: View {
    let model: AgentRowModel

    var body: some View {
        Group {
            if let reference = model.referenceDate {
                Text(model.elapsedText(at: reference))
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(model.elapsedText(at: context.date))
                }
            }
        }
        .font(.pmRef)
        .lineLimit(1)
        .fixedSize()
        .monospacedDigit()
        .foregroundStyle(Palette.ink2)
    }
}

private struct StateIndicator: View {
    let state: RunState

    var body: some View {
        switch state {
        case .running:
            ProgressView().controlSize(.small)
        case .succeeded:
            Glyph(.check).foregroundStyle(Palette.ok)
        case .failed:
            Glyph(.cross).foregroundStyle(Palette.fail)
        case .needsInput:
            Glyph(.question).foregroundStyle(Palette.attention)
        case .stopped:
            Glyph(.stop).foregroundStyle(Palette.ink2)
        case .queued:
            EmptyView()
        }
    }
}

private func demoRow(_ number: UInt8) -> AgentRowModel {
    let workspace = DemoData.workspace()
    let run = workspace.runs.first { $0.id == DemoData.uuid(number) }
    guard let run else { preconditionFailure("Missing demo run \(number)") }
    return AgentsPresentation.row(run, frozenNow: DemoData.now)
}

private struct RowPreviewList: View {
    let rows: [AgentRowModel]

    var body: some View {
        VStack(alignment: .leading, spacing: Padding.s) {
            ForEach(rows) { AgentRow(model: $0) }
        }
        .padding(Padding.m)
        .frame(width: 360)
        .background(Palette.contentBackground)
    }
}

#Preview("Typical") {
    RowPreviewList(rows: [1, 5, 9, 11, 3].map(demoRow))
}

#Preview("Empty summary") {
    RowPreviewList(rows: [AgentsPresentation.row(
        AgentRun(
            id: DemoData.uuid(90),
            repositoryID: DemoData.tabBook.id,
            issueNumber: nil,
            role: .coordinator,
            model: .sonnet,
            state: .queued,
            sessionID: DemoData.uuid(91),
            attempt: 1,
            startedAt: DemoData.now,
            summary: ""
        ),
        frozenNow: DemoData.now
    )])
}

#Preview("Long strings") {
    let long = demoRow(5)
    RowPreviewList(rows: [AgentRowModel(
        id: long.id,
        role: long.role,
        state: long.state,
        title: long.title,
        summary: "Fixing the build errors that the Build agent reported on "
            + "run 1284 after the autoscroll change landed",
        detail: long.detail + " · with a very long extra detail line",
        stateLabel: long.stateLabel,
        startedAt: long.startedAt,
        endedAt: nil,
        frozenNow: DemoData.now
    )])
}

#Preview("Dark") {
    RowPreviewList(rows: [1, 5, 9, 11, 3].map(demoRow))
        .preferredColorScheme(.dark)
}
