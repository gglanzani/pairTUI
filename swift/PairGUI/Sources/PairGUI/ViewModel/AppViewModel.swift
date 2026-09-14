import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppViewModel: ObservableObject {
    private static let lastPathKey = "pairtui.lastDBPath"

    @Published private(set) var db: Database?
    @Published private(set) var dbPath: String?
    @Published var dbOpenError: String?

    @Published private(set) var issues: [Issue] = []
    @Published var columns: [ColumnDef] = ColumnConfigStore.load()
    @Published var filters = Filters()
    @Published var sort = Sort()

    @Published var selectedID: String? {
        didSet { if selectedID != oldValue { loadPreviewBody() } }
    }
    @Published var showPreview = false {
        didSet { if showPreview != oldValue { loadPreviewBody() } }
    }
    @Published private(set) var previewBody: String = ""
    @Published var statusMessage: String = ""
    @Published var lastToggledID: String?

    @Published var isEditing = false
    @Published var editData = EditData()

    @Published var showColumnPicker = false
    @Published var focusSearchToken = UUID()

    // Cycle orders mirror statusOptions/priorityOptions/typeOptions/sortKeys in model.go.
    private let statusCycle = ["open", "closed", ""]
    private let priorityCycle = ["", "p0", "p1", "p2", "p3"]
    private let typeCycle = ["", "task", "bug", "feature", "decision"]
    private let sortCycle: [SortColumn] = [.updated, .created, .priority, .title, .status, .type, .assignee, .estimate]

    var dbLoaded: Bool { db != nil }

    var enabledColumns: [ColumnDef] {
        columns.filter(\.enabled)
    }

    var selectedIssue: Issue? {
        guard let selectedID else { return nil }
        return issues.first { $0.id == selectedID }
    }

    init() {
        if let saved = UserDefaults.standard.string(forKey: Self.lastPathKey),
           FileManager.default.fileExists(atPath: saved) {
            openDatabase(at: saved)
        } else if let found = Database.findDB() {
            openDatabase(at: found)
        }
    }

    func openDatabase(at path: String) {
        do {
            let database = try Database(path: path)
            db = database
            dbPath = path
            dbOpenError = nil
            UserDefaults.standard.set(path, forKey: Self.lastPathKey)
            selectedID = nil
            statusMessage = ""
            refresh()
        } catch {
            dbOpenError = error.localizedDescription
        }
    }

    func refresh() {
        guard let db else { return }
        do {
            issues = try db.fetchIssues(filters: filters, sort: sort)
            if let selectedID, !issues.contains(where: { $0.id == selectedID }) {
                self.selectedID = issues.first?.id
            } else if selectedID == nil {
                selectedID = issues.first?.id
            }
            loadPreviewBody()
        } catch {
            statusMessage = "error: \(error.localizedDescription)"
        }
    }

    private func loadPreviewBody() {
        guard showPreview, let db, let id = selectedID else {
            previewBody = ""
            return
        }
        previewBody = (try? db.fetchBody(id: id)) ?? ""
    }

    // MARK: - Actions

    func toggleStatus(of id: String) {
        guard let db else { return }
        do {
            let newStatus = try db.toggleIssueStatus(id: id)
            statusMessage = "\(id) -> \(newStatus) (Undo available)"
            lastToggledID = id
            refresh()
        } catch {
            statusMessage = "error: \(error.localizedDescription)"
        }
    }

    func toggleSelected() {
        guard let selectedID else { return }
        toggleStatus(of: selectedID)
    }

    func undoLastToggle() {
        guard let id = lastToggledID else { return }
        lastToggledID = nil
        toggleStatus(of: id)
    }

    func openEdit(for id: String) {
        guard let db else { return }
        do {
            editData = try db.fetchIssueForEdit(id: id)
            isEditing = true
        } catch {
            statusMessage = "error: \(error.localizedDescription)"
        }
    }

    func openEditForSelected() {
        guard let selectedID else { return }
        openEdit(for: selectedID)
    }

    /// Sends the selected issue to Things via its `things:///add` URL scheme.
    func sendSelectedToThings() {
        guard let issue = selectedIssue else { return }

        var components = URLComponents()
        components.scheme = "things"
        components.host = ""
        components.path = "/add"
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()

        var queryItems = [
            URLQueryItem(name: "title", value: "\(issue.id): \(issue.title)"),
            URLQueryItem(name: "deadline", value: formatter.string(from: tomorrow)),
        ]
        let notes = [issue.priority, issue.issueType, issue.shortAssignee]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        if !notes.isEmpty {
            queryItems.append(URLQueryItem(name: "notes", value: notes))
        }
        components.queryItems = queryItems

        guard let url = components.url else { return }
        NSWorkspace.shared.open(url)
        statusMessage = "\(issue.id) sent to Things"
    }

    func saveEdit() {
        guard let db else { return }
        do {
            try db.saveIssue(editData)
            statusMessage = "\(editData.id) saved"
            isEditing = false
            refresh()
        } catch {
            statusMessage = "error: \(error.localizedDescription)"
        }
    }

    func cancelEdit() {
        isEditing = false
    }

    // MARK: - Keyboard shortcuts (mirrors updateTable() in model.go)

    func focusSearch() {
        focusSearchToken = UUID()
    }

    @discardableResult
    func clearSearchIfNeeded() -> Bool {
        guard !filters.search.isEmpty else { return false }
        filters.search = ""
        refresh()
        return true
    }

    func cycleStatusFilter() {
        filters.status = nextInCycle(statusCycle, current: filters.status)
        refresh()
    }

    func cyclePriorityFilter() {
        filters.priority = nextInCycle(priorityCycle, current: filters.priority)
        refresh()
    }

    func cycleTypeFilter() {
        filters.type = nextInCycle(typeCycle, current: filters.type)
        refresh()
    }

    func cycleSort() {
        sort.column = nextInCycle(sortCycle, current: sort.column)
        refresh()
    }

    func toggleSortDirection() {
        sort.descending.toggle()
        refresh()
    }

    func moveSelection(by delta: Int) {
        guard !issues.isEmpty else { return }
        let currentIndex = selectedID.flatMap { id in issues.firstIndex(where: { $0.id == id }) }
        let startIndex = currentIndex ?? (delta > 0 ? -1 : issues.count)
        let newIndex = min(max(startIndex + delta, 0), issues.count - 1)
        selectedID = issues[newIndex].id
    }

    func showShortcutHelp() {
        let alert = NSAlert()
        alert.messageText = "Keyboard Shortcuts"
        alert.informativeText = """
            j / k    move selection down / up
            c / x    close or reopen selected issue
            u        undo last close/reopen
            e / a    edit selected issue
            /        search
            f        cycle status filter
            p        cycle priority filter
            t        cycle type filter
            s        cycle sort column
            S        toggle sort direction
            d        toggle body preview
            C        choose columns
            r        reload
            T        send to Things
            esc      clear search
            h / ?    show this help
            """
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func nextInCycle<T: Equatable>(_ options: [T], current: T) -> T {
        guard let idx = options.firstIndex(of: current) else { return options.first ?? current }
        return options[(idx + 1) % options.count]
    }

    // MARK: - Columns

    func toggleColumn(_ key: ColumnKey) {
        guard key != .title, let idx = columns.firstIndex(where: { $0.key == key }) else { return }
        columns[idx].enabled.toggle()
    }

    func closeColumnPicker() {
        showColumnPicker = false
        ColumnConfigStore.save(columns)
    }

    func resizeColumn(_ key: ColumnKey, by delta: CGFloat) {
        guard let idx = columns.firstIndex(where: { $0.key == key }), !columns[idx].flex else { return }
        columns[idx].width = max(30, columns[idx].width + delta)
        ColumnWidthStore.save(columns)
    }

    // MARK: - File picking

    static func pickDatabaseFile() -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Open"
        panel.message = "Choose a pair.db SQLite database"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return url.path
    }
}
