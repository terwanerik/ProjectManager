import SwiftUI

public struct AgentBadge: View {
    private let role: AgentRole
    private let running: Bool

    public init(role: AgentRole, running: Bool = false) {
        self.role = role
        self.running = running
    }

    public var body: some View {
        HStack(spacing: Padding.xxs) {
            Glyph(role.glyph)
            Text(role.name)
                .lineLimit(1)
        }
        .fixedSize()
        .font(.pmCallout.weight(.semibold))
        .foregroundStyle(role.color)
        .pmPulse(running)
        .accessibilityElement(children: .combine)
    }
}

#Preview("All roles, light") {
    VStack(alignment: .leading, spacing: Padding.xs) {
        ForEach(AgentRole.allCases, id: \.self) { role in
            AgentBadge(role: role)
        }
    }
    .padding(Padding.m)
}

#Preview("Running") {
    VStack(alignment: .leading, spacing: Padding.xs) {
        AgentBadge(role: .code, running: true)
        AgentBadge(role: .test, running: true)
    }
    .padding(Padding.m)
}

#Preview("All roles, dark") {
    VStack(alignment: .leading, spacing: Padding.xs) {
        ForEach(AgentRole.allCases, id: \.self) { role in
            AgentBadge(role: role)
        }
    }
    .padding(Padding.m)
    .background(Palette.windowBackground)
    .preferredColorScheme(.dark)
}
