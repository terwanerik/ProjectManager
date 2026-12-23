
## AgentBadge

Glyph plus name in the role's colour. Use `role`; pass `running` only while the agent works. SwiftUI: `Label(role.name, image: "Glyph/\(role.rawValue)").foregroundStyle(role.color)`, with a repeating opacity animation while running.

## AgentRow

One agent run. A turning ring means running; the check, cross and question glyphs mean done, failed and needs you. SwiftUI: a `List` row with selection.

## BoardColumn

A column is one GitHub issue status: Backlog, Todo, In progress, In review or Done. Dragging a card sets that status. SwiftUI: `ScrollView` with `LazyVStack` and `.dropDestination`.

## Glyph

The only icon set in the app. The source is `GLYPHS` in `components/bundle.js`; `assets/Glyphs/*.svg` are its exports. SwiftUI: `Image("Glyph/code")`, never `Image(systemName:)`.

## IssueCard

One plain GitHub issue. Show at most one footer state: `needs` beats `role`, which beats `note`. A card in a stack (group) shows a chip under the title ("auth 2/3 · on #12"); a checked card has an accent outline and a check beside its ref. `StackGroupHeader` sits above the first card of a group in the Todo column. SwiftUI: custom content view, `.draggable` and `.contextMenu`; no glass.

## LogView

Transcript of one run, parsed from Claude Code's session file. SwiftUI: `List` or `Table` in monospaced design, text selectable, follows the tail until you scroll up.

## MenuBarExtra

SwiftUI `MenuBarExtra` with `.menuBarExtraStyle(.window)`. Shows running agents and questions. Actions: Pause/Resume all, Open Project Manager, Quit Project Manager (the app has no Dock icon or main menu while no window is open).

## NeedsYou

The only attention-tinted block. Use it for a blocked question or an approval, one per inspector. The answer is posted to the issue as your comment.

## RelayTrack

The signature element: Triage, Code, Build, Test as four segments. Pass `stages` with `done`, `running`, `failed` or `blocked`; add `labelled` in the inspector. Comment is not a stage. SwiftUI: a small custom view in an `HStack` with one combined accessibility label.

## SettingsGroup

SwiftUI: `Form { Section { Picker, Toggle, LabeledContent } }.formStyle(.grouped)`. Do not rebuild these controls.

## UsageRing

The Claude usage as a ring: fills clockwise from 12 o'clock, with a short tick at the usage limit. Without data it shows the track and a dash. Over the limit the arc turns `attention` and a dot fills the centre. `UsageRingImage` renders it as a template image for the menu bar label. SwiftUI: stroked `Circle` and `trim`, no assets.

## Window

Native window tabs hold `NavigationSplitView`: sidebar, content, `.inspector`. System chrome draws the glass.
