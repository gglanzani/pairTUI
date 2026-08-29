import SwiftUI

struct IssueListView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        GeometryReader { geo in
            let cols = computeColumnWidths(columns: vm.columns, totalWidth: geo.size.width - 20)
            VStack(spacing: 0) {
                headerRow(cols)
                Divider()
                List(vm.issues, selection: $vm.selectedID) { issue in
                    IssueRow(issue: issue, columns: cols)
                        .onTapGesture(count: 2) {
                            vm.openEdit(for: issue.id)
                        }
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
                        if let sortKey = SortColumn(rawValue: c.column.key.rawValue), sortKey == vm.sort.column {
                            Image(systemName: vm.sort.descending ? "chevron.down" : "chevron.up")
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .frame(width: c.width, alignment: .leading)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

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
                    .frame(width: c.width, alignment: .leading)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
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
