import Foundation

/// A sidebar entry of the Repositories window.
public enum HomeSection: String, CaseIterable, Hashable, Identifiable {
    case repositories
    case general
    case github
    case claude
    case rex

    public var id: String { rawValue }

    public var glyph: GlyphName {
        switch self {
        case .repositories: .repos
        case .general: .settings
        case .github: .pr
        case .claude: .code
        case .rex: .mac
        }
    }

    public var title: String {
        switch self {
        case .repositories:
            String(
                localized: "Repositories.Sidebar.Repositories",
                defaultValue: "Repositories"
            )
        case .general:
            String(
                localized: "Repositories.Sidebar.General",
                defaultValue: "General"
            )
        case .github:
            String(
                localized: "Repositories.Sidebar.GitHub",
                defaultValue: "GitHub"
            )
        case .claude:
            String(
                localized: "Repositories.Sidebar.Claude",
                defaultValue: "Claude"
            )
        case .rex:
            String(
                localized: "Repositories.Sidebar.Rex",
                defaultValue: "Rex"
            )
        }
    }
}
