import Foundation
import SQLite3

/// A bound SQL parameter value, since sqlite3's C API has no `Any` binding.
enum SQLValue {
    case text(String)
    case int(Int64)
    case null
}

/// Thin wrapper around the system `sqlite3` C API. Mirrors the queries in
/// the Go TUI's db.go so both tools read/write the same `.pair/pair.db`.
final class Database {
    struct DatabaseError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    let path: String
    private var handle: OpaquePointer?
    private static let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(path: String) throws {
        self.path = path
        var db: OpaquePointer?
        guard sqlite3_open(path, &db) == SQLITE_OK else {
            let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            sqlite3_close(db)
            throw DatabaseError(message: "open db: \(msg)")
        }
        handle = db
        sqlite3_exec(handle, "PRAGMA journal_mode=WAL", nil, nil, nil)
        sqlite3_exec(handle, "PRAGMA busy_timeout=5000", nil, nil, nil)
    }

    deinit {
        sqlite3_close(handle)
    }

    /// Walks up from `directory` looking for `.pair/pair.db`, matching findDB() in main.go.
    static func findDB(startingAt directory: String = FileManager.default.currentDirectoryPath) -> String? {
        var dir = URL(fileURLWithPath: directory)
        while true {
            let candidate = dir.appendingPathComponent(".pair/pair.db")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate.path
            }
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path { break }
            dir = parent
        }
        return nil
    }

    // MARK: - Low-level helpers

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw DatabaseError(message: String(cString: sqlite3_errmsg(handle)))
        }
        return stmt
    }

    private func bind(_ stmt: OpaquePointer, _ values: [SQLValue]) {
        for (i, value) in values.enumerated() {
            let idx = Int32(i + 1)
            switch value {
            case .text(let s):
                sqlite3_bind_text(stmt, idx, s, -1, Self.sqliteTransient)
            case .int(let n):
                sqlite3_bind_int64(stmt, idx, n)
            case .null:
                sqlite3_bind_null(stmt, idx)
            }
        }
    }

    private func columnText(_ stmt: OpaquePointer, _ idx: Int32) -> String {
        guard let cstr = sqlite3_column_text(stmt, idx) else { return "" }
        return String(cString: cstr)
    }

    private func columnOptionalText(_ stmt: OpaquePointer, _ idx: Int32) -> String? {
        sqlite3_column_type(stmt, idx) == SQLITE_NULL ? nil : columnText(stmt, idx)
    }

    private func columnOptionalInt64(_ stmt: OpaquePointer, _ idx: Int32) -> Int64? {
        sqlite3_column_type(stmt, idx) == SQLITE_NULL ? nil : sqlite3_column_int64(stmt, idx)
    }

    private func orderColumn(for column: SortColumn) -> String {
        switch column {
        case .title: return "i.title COLLATE NOCASE"
        case .status: return "i.status"
        case .priority: return "i.priority"
        case .type: return "i.issue_type"
        case .assignee: return "COALESCE(i.assignee, '')"
        case .estimate: return "i.estimate_minutes"
        case .created: return "i.created_at"
        case .updated: return "i.updated_at"
        case .parent: return "COALESCE(i.parent, '')"
        }
    }

    // MARK: - Queries (mirrors db.go)

    func fetchIssues(filters: Filters, sort: Sort) throws -> [Issue] {
        var conditions: [String] = []
        var args: [SQLValue] = []

        if !filters.status.isEmpty {
            conditions.append("i.status = ?")
            args.append(.text(filters.status))
        }
        if !filters.priority.isEmpty {
            conditions.append("i.priority = ?")
            args.append(.text(filters.priority))
        }
        if !filters.type.isEmpty {
            conditions.append("i.issue_type = ?")
            args.append(.text(filters.type))
        }
        if !filters.search.isEmpty {
            conditions.append("i.id IN (SELECT issue_id FROM issues_fts WHERE issues_fts MATCH ?)")
            args.append(.text(filters.search + "*"))
        }

        let whereClause = conditions.isEmpty ? "" : "WHERE " + conditions.joined(separator: " AND ")
        let dir = sort.descending ? "DESC" : "ASC"
        let sql = """
            SELECT i.id, i.title, i.status, i.priority, i.issue_type,
                   COALESCE(i.assignee, ''), i.estimate_minutes,
                   i.created_at, i.updated_at, i.parent, i.external_ref
            FROM issues i
            \(whereClause)
            ORDER BY \(orderColumn(for: sort.column)) \(dir)
            LIMIT 5000
            """

        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bind(stmt, args)

        var issues: [Issue] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            issues.append(Issue(
                id: columnText(stmt, 0),
                title: columnText(stmt, 1),
                status: columnText(stmt, 2),
                priority: columnText(stmt, 3),
                issueType: columnText(stmt, 4),
                assignee: columnText(stmt, 5),
                estimateMinutes: columnOptionalInt64(stmt, 6),
                createdAt: columnText(stmt, 7),
                updatedAt: columnText(stmt, 8),
                parent: columnOptionalText(stmt, 9),
                externalRef: columnOptionalText(stmt, 10)
            ))
        }
        return issues
    }

    /// Bodies are fetched one at a time for the preview pane rather than with
    /// the list query — pulling every issue's body on each refresh dominated
    /// the query cost and is wasted for all but the selected row.
    func fetchBody(id: String) throws -> String {
        let stmt = try prepare("SELECT COALESCE(body, '') FROM issues WHERE id = ?")
        defer { sqlite3_finalize(stmt) }
        bind(stmt, [.text(id)])
        guard sqlite3_step(stmt) == SQLITE_ROW else { return "" }
        return columnText(stmt, 0)
    }

    func fetchIssueForEdit(id: String) throws -> EditData {
        let sql = """
            SELECT id, title, priority, issue_type,
                   assignee, estimate_minutes, notes, parent, body
            FROM issues WHERE id = ?
            """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bind(stmt, [.text(id)])
        guard sqlite3_step(stmt) == SQLITE_ROW else {
            throw DatabaseError(message: "issue not found: \(id)")
        }

        var d = EditData()
        d.id = columnText(stmt, 0)
        d.title = columnText(stmt, 1)
        d.priority = columnText(stmt, 2)
        d.type = columnText(stmt, 3)
        d.assignee = columnOptionalText(stmt, 4) ?? ""
        if let est = columnOptionalInt64(stmt, 5) {
            d.estimate = String(est)
        }
        d.notes = columnOptionalText(stmt, 6) ?? ""
        d.parent = columnOptionalText(stmt, 7) ?? ""
        d.body = columnText(stmt, 8)
        return d
    }

    func saveIssue(_ d: EditData) throws {
        let sql = """
            UPDATE issues
            SET title            = ?,
                priority         = ?,
                issue_type       = ?,
                assignee         = NULLIF(?, ''),
                estimate_minutes = ?,
                notes            = NULLIF(?, ''),
                parent           = NULLIF(?, ''),
                body             = ?,
                updated_at       = datetime('now')
            WHERE id = ?
            """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }

        let trimmedEstimate = d.estimate.trimmingCharacters(in: .whitespaces)
        let estimateValue: SQLValue = trimmedEstimate.isEmpty
            ? .null
            : .int(Int64(trimmedEstimate) ?? 0)

        bind(stmt, [
            .text(d.title),
            .text(d.priority),
            .text(d.type),
            .text(d.assignee),
            estimateValue,
            .text(d.notes),
            .text(d.parent),
            .text(d.body),
            .text(d.id),
        ])
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw DatabaseError(message: String(cString: sqlite3_errmsg(handle)))
        }
    }

    @discardableResult
    func toggleIssueStatus(id: String) throws -> String {
        let updateSQL = """
            UPDATE issues
            SET status    = CASE WHEN status = 'open' THEN 'closed' ELSE 'open' END,
                updated_at = datetime('now'),
                closed_at  = CASE WHEN status = 'open' THEN datetime('now') ELSE NULL END
            WHERE id = ?
            """
        let updateStmt = try prepare(updateSQL)
        bind(updateStmt, [.text(id)])
        guard sqlite3_step(updateStmt) == SQLITE_DONE else {
            let msg = String(cString: sqlite3_errmsg(handle))
            sqlite3_finalize(updateStmt)
            throw DatabaseError(message: msg)
        }
        sqlite3_finalize(updateStmt)

        let selectStmt = try prepare("SELECT status FROM issues WHERE id = ?")
        defer { sqlite3_finalize(selectStmt) }
        bind(selectStmt, [.text(id)])
        guard sqlite3_step(selectStmt) == SQLITE_ROW else {
            throw DatabaseError(message: "issue not found after toggle: \(id)")
        }
        return columnText(selectStmt, 0)
    }
}
