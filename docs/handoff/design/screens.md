# Window and screens

## Structure in SwiftUI

| Part | Native component |
|---|---|
| Repository tabs | Native window tabbing: `WindowGroup(for: Repository.ID.self)` with `NSWindow.tabbingMode = .preferred`. ⌘T opens Repositories. Tabs can be dragged out into windows. |
| Attention dot on a tab | `NSWindowTab.accessoryView` |
| Sidebar, content, inspector | `NavigationSplitView` with `List` sidebar and `.inspector` |
| Toolbar | `.toolbar` with `ToolbarItemGroup` and `ToolbarSpacer`, `.searchable`, `.navigationSubtitle` |
| Repositories | `NavigationSplitView`: sidebar of Repositories plus the app settings sections; detail is a `LazyVGrid` of repository cards with an add card |
| Board | Four `ScrollView` columns; `.draggable` and `.dropDestination` |
| Agents | `List` plus log view |
| Coordinator | Scrolling transcript and a composer with `.glassEffect()`. Replies render as markdown; tool output is a monospace block with `+`/`-` line colours |
| Repository settings | `Form` with `.formStyle(.grouped)` |
| App settings (⌘,) | `Settings` scene: GitHub account, Claude Code path, Rex, notifications |
| Background | `MenuBarExtra`, `SMAppService` login item, user notifications, Dock badge for blocked issues. Menu-bar-only mode: with no window open the Dock icon is hidden (and the Dock badge with it); it returns when a window opens. The panel has a Quit button |
| Menu bar label | The `UsageRing` as a template image once usage is known (limit tick, attention colour and centre dot when over the limit), else the app glyph. The accessibility label adds the usage percent. |
| Menu bar panel usage | Between the agent rows and the buttons, hidden without data: "Claude usage", a bar with value and reset time for Session and Week, "New runs wait for your usage to reset" in `attention` when over the limit, and a button "Use 100% until reset" ("Stop override" while active). |
| General settings usage limit | A `Slider` from 20 to 100 in steps of 5 with its value beside it, and a toggle "Use 100% until it resets". Both save on change. |
| Background | `MenuBarExtra`, `SMAppService` login item, user notifications, Dock badge for blocked issues |

## Board: groups (stacks)

- **Multi-select.** ⌘-click on a Todo card checks it (accent outline and a check beside the ref); "Select" and "Deselect" in the card menu do the same. A group action on a checked card applies to all checked cards, in queue order.
- **Card menu (Todo).** "Add to group ▸ <name> / New group…" and, for a member, "Remove from group" (removes the issue and everything stacked above it). "New group…" asks for the feature name in a sheet.
- **Group header.** The Todo column shows the cards of a group together under a header "<name> · <n> issues". Its menu has "Delete group", which removes every `stack:<name>` label.
- **Stack chip.** A card of a group shows "<name> 2/3 · on #12" under its title.
- **Inspector.** Shows "Stacked on #12 · <title>" and "Next in the stack #14 · <title>" as links that select the neighbour.

## Menu bar and keys

Every toolbar action is also a menu command.

| Command | Keys |
|---|---|
| New tab (Repositories) | ⌘T |
| New issue | ⌘N |
| Board, Agents, Coordinator, Settings | ⌘1 – ⌘4 |
| Toggle inspector | ⌥⌘I |
| Pause agents | ⌘. |
| Move issue to Todo | ⌘↩ |
| Search | ⌘F |
| Refresh | ⌘R |

## States to build

- **No account:** one `ContentUnavailableView` with "Sign in to GitHub".
- **No tracked repository:** the grid holds only the add card.
- **Empty column:** keep the column, no placeholder art.
- **Offline or GitHub rate limit:** a line under the toolbar title; agents already running continue.

## Window size

Minimum 960 × 600. Below 1200 wide, the inspector overlays instead of squeezing the board.
