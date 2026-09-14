import AppKit
import SwiftUI

struct IssueListView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        GeometryReader { geo in
            let cols = computeColumnWidths(columns: vm.columns, totalWidth: geo.size.width - 20)
            VStack(spacing: 0) {
                headerRow(cols)
                Divider()
                ScrollViewReader { proxy in
                    List(vm.issues, selection: $vm.selectedID) { issue in
                        IssueRow(issue: issue, columns: cols)
                            // simultaneousGesture, not onTapGesture: a plain
                            // count-2 tap recognizer on the row competes with
                            // the List's own click-to-select and swallows a
                            // large share of single clicks.
                            .simultaneousGesture(
                                TapGesture(count: 2).onEnded {
                                    vm.openEdit(for: issue.id)
                                }
                            )
                            .contextMenu {
                                Button(issue.status == "closed" ? "Reopen" : "Close") {
                                    vm.toggleStatus(of: issue.id)
                                }
                                Button("Edit…") {
                                    vm.openEdit(for: issue.id)
                                }
                            }
                    }
                    .listStyle(.plain)
                    .onChange(of: vm.selectedID) { id in
                        // Keep j/k-driven selection visible.
                        guard let id else { return }
                        proxy.scrollTo(id, anchor: nil)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func headerRow(_ cols: [ColumnWidth]) -> some View {
        HStack(spacing: 8) {
            ForEach(cols) { c in
                Button {
                    sortBy(c.column.key)
                } label: {
                    HStack(spacing: 4) {
                        Text(c.column.label)
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if let sortKey = SortColumn(rawValue: c.column.key.rawValue), sortKey == vm.sort.column {
                            Image(systemName: vm.sort.descending ? "chevron.down" : "chevron.up")
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(width: c.width, height: Self.headerHeight, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // The handle straddles the inter-column gap so it never eats
                // into the label's own width.
                .overlay(alignment: .trailing) {
                    if !c.column.flex {
                        ColumnResizeHandle(height: Self.headerHeight) { delta in
                            vm.resizeColumn(c.column.key, by: delta)
                        }
                        .offset(x: 4)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .frame(height: Self.headerHeight + 8)
    }

    private static let headerHeight: CGFloat = 18

    private func sortBy(_ key: ColumnKey) {
        guard let column = SortColumn(rawValue: key.rawValue) else { return }
        if vm.sort.column == column {
            vm.sort.descending.toggle()
        } else {
            vm.sort.column = column
            vm.sort.descending = true
        }
        vm.refresh()
    }
}

struct IssueRow: View {
    var issue: Issue
    var columns: [ColumnWidth]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(columns) { c in
                cell(for: c)
                    .frame(width: c.width, height: 16, alignment: .leading)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func cell(for c: ColumnWidth) -> some View {
        let text = issue.cell(for: c.column.key)
        switch c.column.key {
        case .status:
            Text(text)
                .foregroundStyle(text == "open" ? Color.green : Color.secondary)
        case .priority:
            Text(text.uppercased())
                .foregroundStyle(priorityColor(text))
        default:
            Text(text)
        }
    }

    private func priorityColor(_ p: String) -> Color {
        switch p {
        case "p0": return .red
        case "p1": return .orange
        case "p2": return .yellow
        default: return .secondary
        }
    }
}

/// Drag-to-resize handle placed at the trailing edge of a header column.
private struct ColumnResizeHandle: View {
    var height: CGFloat
    var onDrag: (CGFloat) -> Void
    @State private var lastTranslation: CGFloat = 0
    @State private var hovering = false

    var body: some View {
        Rectangle()
            .fill(Color.secondary.opacity(hovering ? 0.5 : 0.2))
            .frame(width: 1, height: height)
            .frame(width: 9, height: height)
            .contentShape(Rectangle())
            .onHover { inside in
                hovering = inside
                if inside {
                    NSCursor.resizeLeftRight.push()
                } else {
                    NSCursor.pop()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        onDrag(value.translation.width - lastTranslation)
                        lastTranslation = value.translation.width
                    }
                    .onEnded { _ in
                        lastTranslation = 0
                    }
            )
    }
}
