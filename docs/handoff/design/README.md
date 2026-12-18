Project Manager is a macOS 26+ app that runs Claude Code on your own Mac and steers it with plain GitHub issues. It replaces the earlier one-repository script with a native app for many repositories.

## Principles

- **System first.** Use the SwiftUI control if one exists. Custom drawing is allowed for three things only: the stage track, the issue card and the log line.
- **One idea of our own: the relay.** An issue is handed from agent to agent. Each agent has a fixed hue, glyph and name, and the stage track shows where the issue is.
- **GitHub is the truth.** The board is the GitHub issue status; `ready` and `blocked` are labels. Nothing important lives only in the app.
- **You decide what starts and what ships.** Only you move an issue to Todo. Agents never merge pull requests or close issues.

## Voice

Short sentences, sentence case, no emoji in the interface. Name the agent as the actor: "Code opened pull request #61". Buttons say what they do: "Send answer", "Move to Todo". Say "Needs your answer", not "Blocked (user input required)".

## Colour

- Surfaces are neutral: `window-bg`, `column-bg`, `card-bg`, `content-bg`. Text is `ink` or `ink-2`. In SwiftUI use the semantic system colours named in each token's note.
- `accent` is the only app tint. Set it as the asset catalog AccentColor, so a user's own accent choice in System Settings still wins.
- Agent hues (`agent-triage`, `agent-code`, `agent-build`, `agent-test`, `agent-comment`, `agent-coordinator`) mark who is acting. Never use them for status.
- Status is `ok`, `fail` and `attention`, always with a glyph or words.

## Type

SF Pro through SwiftUI text styles (`large-title` … `caption`). SF Mono (`log`, `ref`) for anything a machine wrote: logs, branches, paths, issue numbers. Bundle no fonts.

## Glass and surfaces

Liquid Glass belongs to navigation only: toolbar, sidebar, window tab bar, composer, menu bar panel. Cards, columns, forms and logs stay solid. Never imitate glass with blur; `glass-bg` exists only so these web previews can suggest it. Radii are concentric: `radius-window` › `radius-panel` › `radius-card` › `radius-control`.

## Iconography

One set: our own glyphs. **No SF Symbols.** `GLYPHS` in `components/bundle.js` is the source of truth; `assets/Glyphs/*.svg` are exports of it. To add or change an icon, edit `GLYPHS`, then re-export. Never edit an SVG on its own.

- **Drawing:** 24-unit grid, 1.8 stroke, round caps and joins, no fills, no outlined circles around toolbar icons.
- **In Xcode:** add the SVGs to the asset catalog in a `Glyph` folder with Provides Namespace, Preserve Vector Data and Render As Template. Use `Image("Glyph/code")` or `Label("Code", image: "Glyph/code")`.
- **Size:** 16 pt in toolbar and sidebar, 13 pt beside text. Scale with `@ScaledMetric`, because images do not follow text size the way symbols do.
- **Accessibility:** give every icon-only button a label.
- **System chrome:** window controls, pop-up chevrons, the search field and toolbar overflow are drawn by macOS and keep Apple's artwork.

| Meaning | Glyph |
|---|---|
| Agents | `coordinator` `triage` `comment` `code` `build` `test` |
| Navigation | `board` `agents` `actions` `settings` `repos` `sidebar` `inspector` |
| Status | `question` (needs you), `check`, `cross` |
| Actions | `plus` `pause` `stop` `send` `search` `external` |
| Objects | `pr` `mac` `app` (menu bar), `chevrons` |

## Motion

A running agent has a turning ring or a pulsing glyph. Cards move between columns with the system spring. With Reduce Motion, nothing loops; the words still say "running".
