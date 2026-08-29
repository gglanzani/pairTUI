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

    @Published var selectedID: String?
    @Published var showPreview = false
    @Published var statusMessage: String = ""
    @Published var lastToggledID: String?

    @Published var isEditing = false
    @Published var editData = EditData()

    @Published var showColumnPicker = false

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
        } catch {
            statusMessage = "error: \(error.localizedDescription)"
        }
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

    // MARK: - Columns

    func toggleColumn(_ key: ColumnKey) {
        guard key != .title, let idx = columns.firstIndex(where: { $0.key == key }) else { return }
        columns[idx].enabled.toggle()
    }

    func closeColumnPicker() {
        showColumnPicker = false
        ColumnConfigStore.save(columns)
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
