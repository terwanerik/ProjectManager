/// One case per `design/glyphs/*.svg`; asset names live in `Glyph/`.
nonisolated public enum GlyphName: String, CaseIterable, Sendable {
    case actions
    case agents
    case app
    case archive
    case board
    case build
    case check
    case chevrons
    case code
    case comment
    case coordinator
    case cross
    case external
    case inspector
    case mac
    case pause
    case plus
    case pr
    case question
    case refresh
    case repos
    case search
    case send
    case settings
    case sidebar
    case stop
    case test
    case triage

    public var assetName: String { "Glyph/\(rawValue)" }
}
