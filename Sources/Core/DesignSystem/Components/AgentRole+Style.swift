import SwiftUI

extension AgentRole {
    public var color: Color {
        switch self {
        case .coordinator: Palette.agentCoordinator
        case .triage: Palette.agentTriage
        case .comment: Palette.agentComment
        case .code: Palette.agentCode
        case .build: Palette.agentBuild
        case .test: Palette.agentTest
        }
    }

    public var glyph: GlyphName {
        switch self {
        case .coordinator: .coordinator
        case .triage: .triage
        case .comment: .comment
        case .code: .code
        case .build: .build
        case .test: .test
        }
    }
}
