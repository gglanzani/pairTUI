# pairtui

![](icon.svg)

Terminal UI for browsing and updating issues stored in a Pair SQLite database.

It uses [Bubble Tea](https://github.com/charmbracelet/bubbletea) and looks for `.pair/pair.db` by walking up from the current directory, or you can pass a database path explicitly.

## Requirements

- Go 1.23+
- A SQLite database compatible with the queries in `db.go`

## Run

```bash
go run .
```

Use an explicit database path when needed:

```bash
go run . --db /path/to/pair.db
```

Build a binary:

```bash
go build .
```

## What it does

- Shows issues in a sortable table
- Defaults to `status = open`
- Supports text search through the `issues_fts` full-text index
- Lets you close or reopen issues
- Lets you edit title, priority, type, assignee, estimate, parent, notes, and body
- Can show a body preview pane
- Persists visible column choices in your user config directory

## Keyboard shortcuts

| Key | Action |
| --- | --- |
| `j` / `k` or arrow keys | Move through issues |
| `g` / `G` | Jump to first / last row |
| `c` or `x` | Close or reopen the selected issue |
| `u` | Undo the last close/reopen action |
| `e` | Open the edit form |
| `/` | Start text search |
| `f` | Cycle status filter: `open -> closed -> all` |
| `p` | Cycle priority filter |
| `t` | Cycle type filter |
| `s` | Cycle sort column |
| `S` | Toggle sort direction |
| `d` | Show or hide the body preview |
| `ctrl+d` / `ctrl+u` | Scroll the preview |
| `C` | Open the column picker |
| `r` | Reload from the database |
| `?` | Open help |
| `q` | Quit |

## Edit form

- `Tab`, `j`, `k`, `up`, `down`: move between fields
- `h` / `l` or left / right: change enum values
- `Enter`: save the current form
- On the `Body` field, `Enter` opens `$EDITOR` (or `$VISUAL`, falling back to `vi`)
- `Esc`: cancel editing

## Database expectations

The app reads from an `issues` table and uses an `issues_fts` FTS table for search.

The current code expects these fields to exist on `issues`:

- `id`
- `title`
- `status`
- `priority`
- `issue_type`
- `assignee`
- `estimate_minutes`
- `created_at`
- `updated_at`
- `closed_at`
- `parent`
- `external_ref`
- `notes`
- `body`

The search query expects `issues_fts` to expose `issue_id`.

## GUI

A native macOS SwiftUI GUI with feature parity, reading/writing the same
`.pair/pair.db`, lives in [`swift/PairGUI`](swift/PairGUI). See its README
for build and run instructions.

## Column config

Visible columns are saved under Go's user config directory:

```text
$XDG_CONFIG_HOME/pairtui/columns.json
```

For example, on macOS this is typically:

```text
~/Library/Application Support/pairtui/columns.json
```
