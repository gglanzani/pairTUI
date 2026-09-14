# PairGUI

A native macOS SwiftUI GUI for browsing and updating issues stored in a Pair
SQLite database — a graphical counterpart to the `pairtui` terminal app in
the repository root, reading and writing the same `.pair/pair.db` file.

It's a Swift Package (no Xcode project file needed) that talks to SQLite
directly through Apple's system `SQLite3` module — no third-party
dependencies.

## Requirements

- macOS 13 (Ventura) or later
- Xcode 15+ (or the Swift 5.9+ toolchain from the command line)

## Run

`swift run` builds a bare command-line executable, not a real `.app` — macOS
then launches it as a background process still attached to your terminal,
with no proper Dock/menu-bar identity, so it behaves strangely (odd window
activation, no icon, stays tied to the shell). Use the packaging script
instead, which builds a real `PairGUI.app` bundle and runs it like a normal
Mac app:

```bash
./build_app.sh --open
```

(Omit `--open` to just build `PairGUI.app` in this directory without
launching it.)

The app icon is generated from `Resources/AppIcon.svg` by `make_icon.sh`,
which `build_app.sh` runs for you. It needs `rsvg-convert`
(`brew install librsvg`); without it the checked-in `Resources/AppIcon.icns`
is reused as-is.

Or open `Package.swift` in Xcode (File > Open) and run the `PairGUI` scheme.

On launch it looks for `.pair/pair.db` by walking up from the current
directory (same as the TUI), then falls back to the last database you
opened. If neither is found, it shows a "Choose Database…" screen — pick a
`pair.db` file with the file picker, or use **Database > Open Database…**
(⌘O) at any time to switch databases.

Building a release binary:

```bash
swift build -c release
```

## Feature parity with the TUI

| pairtui (terminal)                          | PairGUI (this app)                                  |
| -------------------------------------------- | ---------------------------------------------------- |
| Sortable table, `j`/`k`/arrows to move        | Native list with click-to-select, arrow-key navigation |
| `s` cycle sort column, `S` toggle direction    | Click a column header to sort; click again to flip direction |
| `f`/`p`/`t` cycle status/priority/type filters | Segmented control + pickers in the filter bar |
| `/` search (FTS)                              | Search field in the filter bar (press Return to apply) |
| `c`/`x` close or reopen, `u` undo             | Toolbar button / row context menu; Undo button in the status bar |
| `e` open edit form                            | Double-click a row, or Edit toolbar button / ⌘E |
| `d` toggle body preview                        | Preview toggle in the toolbar, shown as a side panel |
| `C` column picker                             | Columns toolbar button, opens a picker sheet |
| `r` reload                                    | Reload toolbar button / ⌘R |
| Column choices persisted to `columns.json`     | Same file: `~/Library/Application Support/pairtui/columns.json` |

Editing a `Body` field opens `$EDITOR` in the terminal version; in the GUI
it's just a multi-line text editor in the edit sheet — there's no reason to
shell out to an external editor in a native app.

## Project layout

```
Sources/PairGUI/
  PairGUIApp.swift          App entry point, menu commands
  Models/                   Issue, ColumnDef, Filters, Sort, EditData
  Database/Database.swift   SQLite3 wrapper (mirrors db.go's queries)
  ViewModel/AppViewModel.swift   Observable state + actions
  Views/                    SwiftUI views (filter bar, list, edit sheet, …)
```

## Known limitations

- This was authored in an environment without a macOS/Xcode toolchain, so it
  hasn't been compiled or run yet — build it locally and file/fix any
  compiler errors that turn up (SwiftUI's `Table`-adjacent APIs and layout
  edge cases sometimes need small corrections between OS versions).
- The header row and list rows are laid out independently, so column edges
  may be off by a few points depending on macOS's default `List` row
  insets; nudge the padding in `IssueListView.swift` if you want pixel-exact
  alignment.
- No multi-select or bulk close/reopen (the TUI doesn't have it either).
