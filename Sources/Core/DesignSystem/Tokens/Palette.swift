import SwiftUI

/// Semantic colors from `docs/handoff/design/tokens.json`, light and dark.
nonisolated public enum Palette {
    /// Token `window-bg`.
    public static let windowBackground = Color("Palette/windowBackground")
    /// Token `content-bg`.
    public static let contentBackground = Color("Palette/contentBackground")
    /// Token `column-bg`.
    public static let columnBackground = Color("Palette/columnBackground")
    /// Token `card-bg`.
    public static let cardBackground = Color("Palette/cardBackground")
    /// Token `separator`.
    public static let separator = Color("Palette/separator")
    /// Token `control-bg`.
    public static let controlBackground = Color("Palette/controlBackground")
    /// Token `ink`.
    public static let ink = Color("Palette/ink")
    /// Token `ink-2`.
    public static let ink2 = Color("Palette/ink2")
    /// Token `on-accent`.
    public static let onAccent = Color("Palette/onAccent")
    /// Token `accent-soft`.
    public static let accentSoft = Color("Palette/accentSoft")
    /// Token `agent-coordinator`.
    public static let agentCoordinator = Color("Palette/agentCoordinator")
    /// Token `agent-triage`.
    public static let agentTriage = Color("Palette/agentTriage")
    /// Token `agent-comment`.
    public static let agentComment = Color("Palette/agentComment")
    /// Token `agent-code`.
    public static let agentCode = Color("Palette/agentCode")
    /// Token `agent-build`.
    public static let agentBuild = Color("Palette/agentBuild")
    /// Token `agent-test`.
    public static let agentTest = Color("Palette/agentTest")
    /// Token `ok`.
    public static let ok = Color("Palette/ok")
    /// Token `fail`.
    public static let fail = Color("Palette/fail")
    /// Token `attention`.
    public static let attention = Color("Palette/attention")
    /// Token `attention-soft`.
    public static let attentionSoft = Color("Palette/attentionSoft")
    /// Token `fail-soft`.
    public static let failSoft = Color("Palette/failSoft")
}
