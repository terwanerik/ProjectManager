import Foundation

/// A sidebar entry of a repository window; ⌘1 to ⌘5 select by order.
public enum RepositorySection: String, CaseIterable, Hashable, Identifiable {
    case board
    case agents
    case actions
    case coordinator
    case settings

    public var id: String { rawValue }

    public var glyph: GlyphName {
        switch self {
        case .board: .board
        case .agents: .agents
        case .actions: .actions
        case .coordinator: .coordinator
        case .settings: .settings
        }
    }

    public var title: String {
        switch self {
        case .board:
            String(localized: "Shell.Section.Board", defaultValue: "Board")
        case .agents:
            String(localized: "Shell.Section.Agents", defaultValue: "Agents")
        case .actions:
            String(localized: "Shell.Section.Actions", defaultValue: "Actions")
        case .coordinator:
            String(
                localized: "Shell.Section.Coordinator",
                defaultValue: "Coordinator"
            )
        case .settings:
            String(
                localized: "Shell.Section.Settings",
                defaultValue: "Settings"
            )
        }
    }
}
