import CoreGraphics

/// A resolved column + on-screen width for the current container size.
struct ColumnWidth: Identifiable {
    var column: ColumnDef
    var width: CGFloat
    var id: ColumnKey { column.key }
}

/// Distributes available width across enabled columns: fixed columns keep
/// their configured width, and the flex column (Title) takes the rest.
/// Mirrors the width math in rebuildTable() in model.go.
func computeColumnWidths(columns: [ColumnDef], totalWidth: CGFloat) -> [ColumnWidth] {
    let enabled = columns.filter(\.enabled)
    let spacing: CGFloat = 8 * CGFloat(max(enabled.count - 1, 0))
    let fixedWidth = enabled.filter { !$0.flex }.reduce(CGFloat(0)) { $0 + $1.width }
    let flexWidth = max(totalWidth - fixedWidth - spacing, 80)
    return enabled.map { col in
        ColumnWidth(column: col, width: col.flex ? flexWidth : col.width)
    }
}
