import Foundation
import SwiftUI

public struct RelayTrack: View {
    private let progress: RelayProgress
    private let labelled: Bool

    public init(progress: RelayProgress, labelled: Bool = false) {
        self.progress = progress
        self.labelled = labelled
    }

    public var body: some View {
        HStack(alignment: .top, spacing: Padding.xxs) {
            ForEach(AgentRole.stages, id: \.self) { role in
                let state = progress.state(of: role)
                VStack(alignment: .leading, spacing: Padding.xxs) {
                    SegmentView(role: role, state: state)
                    if labelled {
                        CaptionView(role: role, state: state)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        AgentRole.stages
            .map { "\($0.name) \(Self.spoken(progress.state(of: $0)))" }
            .joined(separator: ", ")
    }

    private static func spoken(_ state: StageState) -> String {
        switch state {
        case .pending:
            String(
                localized: "RelayTrack.State.Pending",
                defaultValue: "pending"
            )
        case .running:
            String(
                localized: "RelayTrack.State.Running",
                defaultValue: "running"
            )
        case .done:
            String(localized: "RelayTrack.State.Done", defaultValue: "done")
        case .failed:
            String(localized: "RelayTrack.State.Failed", defaultValue: "failed")
        case .blocked:
            String(
                localized: "RelayTrack.State.Blocked",
                defaultValue: "needs you"
            )
        }
    }
}

private let segmentHeight: CGFloat = 4
private let runningFraction: CGFloat = 0.6

private struct SegmentView: View {
    let role: AgentRole
    let state: StageState

    var body: some View {
        switch state {
        case .pending:
            bar(Palette.separator)
        case .done:
            bar(role.color)
        case .running:
            bar(Palette.separator)
                .overlay(alignment: .leading) {
                    GeometryReader { geometry in
                        bar(role.color)
                            .frame(width: geometry.size.width * runningFraction)
                            .pmPulse(true)
                    }
                }
        case .failed:
            DashedLine().stroke(
                Palette.fail,
                style: StrokeStyle(lineWidth: segmentHeight, dash: [3, 2])
            )
            .frame(height: segmentHeight)
        case .blocked:
            DashedLine().stroke(
                Palette.attention,
                style: StrokeStyle(lineWidth: segmentHeight, dash: [3, 2])
            )
            .frame(height: segmentHeight)
        }
    }

    private func bar(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: Radius.segment)
            .fill(color)
            .frame(height: segmentHeight)
    }
}

nonisolated private struct DashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

private struct CaptionView: View {
    let role: AgentRole
    let state: StageState

    var body: some View {
        HStack(spacing: Padding.xxs) {
            if let glyph {
                Glyph(glyph)
            }
            Text(role.name)
        }
        .font(.pmCaption)
        .foregroundStyle(color)
    }

    private var glyph: GlyphName? {
        switch state {
        case .done: .check
        case .failed: .cross
        case .blocked: .question
        case .pending, .running: nil
        }
    }

    private var color: Color {
        switch state {
        case .done: role.color
        case .failed: Palette.fail
        case .blocked: Palette.attention
        case .pending, .running: Palette.ink2
        }
    }
}

private func sample(
    _ triage: StageState,
    _ code: StageState,
    _ build: StageState,
    _ test: StageState
) -> RelayProgress {
    RelayProgress(
        states: [.triage: triage, .code: code, .build: build, .test: test]
    )
}

#Preview("Mixed") {
    VStack(spacing: Padding.m) {
        RelayTrack(progress: sample(.pending, .pending, .pending, .pending))
        RelayTrack(progress: sample(.done, .running, .pending, .pending))
        RelayTrack(progress: sample(.done, .done, .done, .running))
        RelayTrack(progress: sample(.done, .done, .done, .done))
    }
    .frame(width: 280)
    .padding(Padding.m)
}

#Preview("Labelled") {
    VStack(spacing: Padding.m) {
        RelayTrack(
            progress: sample(.done, .blocked, .failed, .pending),
            labelled: true
        )
        RelayTrack(
            progress: sample(.done, .done, .done, .running),
            labelled: true
        )
    }
    .frame(width: 280)
    .padding(Padding.m)
}

#Preview("Labelled, dark") {
    RelayTrack(
        progress: sample(.done, .blocked, .failed, .pending),
        labelled: true
    )
    .frame(width: 280)
    .padding(Padding.m)
    .background(Palette.windowBackground)
    .preferredColorScheme(.dark)
}
