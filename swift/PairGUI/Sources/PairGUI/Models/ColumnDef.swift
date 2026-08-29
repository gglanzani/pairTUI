import Foundation

/// Column identifiers, matching the `key` values used in columns.go / db.go.
enum ColumnKey: String, Codable, CaseIterable {
    case id, title, status, priority, type, assignee, estimate, created, updated, parent
    case externalRef = "external_ref"
}

struct ColumnDef: Identifiable, Equatable {
    var key: ColumnKey
    var label: String
    var width: CGFloat
    var enabled: Bool
    var flex: Bool = false

    var id: ColumnKey { key }
}

/// Default column set + widths, mirroring `allColumns` in columns.go.
let defaultColumns: [ColumnDef] = [
    ColumnDef(key: .id, label: "ID", width: 140, enabled: false),
    ColumnDef(key: .title, label: "Title", width: 0, enabled: true, flex: true),
    ColumnDef(key: .status, label: "Status", width: 70, enabled: true),
    ColumnDef(key: .priority, label: "Pri", width: 44, enabled: true),
    ColumnDef(key: .type, label: "Type", width: 80, enabled: true),
    ColumnDef(key: .assignee, label: "Assignee", width: 110, enabled: true),
    ColumnDef(key: .estimate, label: "Est", width: 50, enabled: false),
    ColumnDef(key: .created, label: "Created", width: 70, enabled: false),
    ColumnDef(key: .updated, label: "Updated", width: 70, enabled: true),
    ColumnDef(key: .parent, label: "Parent", width: 140, enabled: false),
    ColumnDef(key: .externalRef, label: "Ext Ref", width: 90, enabled: false),
]

/// Persists visible-column choices to the same JSON shape the Go app uses,
/// so both tools can share `~/Library/Application Support/pairtui/columns.json`.
enum ColumnConfigStore {
    private struct SavedColumn: Codable {
        var key: String
        var enabled: Bool
    }
    private struct SavedConfig: Codable {
        var columns: [SavedColumn]
    }

    static func configURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("pairtui").appendingPathComponent("columns.json")
    }

    static func load() -> [ColumnDef] {
        var cols = defaultColumns
        guard let data = try? Data(contentsOf: configURL()) else { return cols }
        guard let cfg = try? JSONDecoder().decode(SavedConfig.self, from: data) else { return cols }
        for saved in cfg.columns {
            guard let key = ColumnKey(rawValue: saved.key) else { continue }
            if let idx = cols.firstIndex(where: { $0.key == key }) {
                cols[idx].enabled = saved.enabled
            }
        }
        return cols
    }

    static func save(_ cols: [ColumnDef]) {
        let cfg = SavedConfig(columns: cols.map { SavedColumn(key: $0.key.rawValue, enabled: $0.enabled) })
        guard let data = try? JSONEncoder().encode(cfg) else { return }
        let url = configURL()
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url)
    }
}
