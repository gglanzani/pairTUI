import Foundation

/// Mirrors the `issues` row shape used by the Go TUI (see db.go's `Issue`).
struct Issue: Identifiable, Equatable, Hashable {
    var id: String
    var title: String
    var status: String
    var priority: String
    var issueType: String
    var assignee: String
    var estimateMinutes: Int64?
    var createdAt: String
    var updatedAt: String
    var parent: String?
    var externalRef: String?
    var body: String

    var shortAssignee: String {
        if let at = assignee.firstIndex(of: "@"), at != assignee.startIndex {
            return String(assignee[assignee.startIndex..<at])
        }
        return assignee
    }

    var estimateDisplay: String {
        guard let mins = estimateMinutes else { return "" }
        let h = mins / 60
        let m = mins % 60
        if h > 0 && m > 0 { return "\(h)h\(m)m" }
        if h > 0 { return "\(h)h" }
        return "\(m)m"
    }

    var createdDisplay: String { Issue.shortDate(createdAt) }
    var updatedDisplay: String { Issue.shortDate(updatedAt) }

    /// Renders a stored timestamp as "MM-dd", matching formatDate() in model.go.
    static func shortDate(_ s: String) -> String {
        let isoWithFraction = ISO8601DateFormatter()
        isoWithFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        let date = isoWithFraction.date(from: s) ?? iso.date(from: s) ?? Self.sqliteFormatter.date(from: s)
        if let date {
            let out = DateFormatter()
            out.dateFormat = "MM-dd"
            return out.string(from: date)
        }
        if s.count >= 10 {
            let start = s.index(s.startIndex, offsetBy: 5)
            let end = s.index(s.startIndex, offsetBy: 10)
            return String(s[start..<end])
        }
        return s
    }

    private static let sqliteFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    func cell(for key: ColumnKey) -> String {
        switch key {
        case .id: return id
        case .title: return title
        case .status: return status
        case .priority: return priority
        case .type: return issueType
        case .assignee: return shortAssignee
        case .estimate: return estimateDisplay
        case .created: return createdDisplay
        case .updated: return updatedDisplay
        case .parent: return parent ?? ""
        case .externalRef: return externalRef ?? ""
        }
    }
}
