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

    // Derived display strings are computed once at construction: they used to
    // be computed properties, and cell(for:) is called for every visible cell
    // on every redraw, which made date formatting a per-frame cost.
    let shortAssignee: String
    let estimateDisplay: String
    let createdDisplay: String
    let updatedDisplay: String

    init(
        id: String,
        title: String,
        status: String,
        priority: String,
        issueType: String,
        assignee: String,
        estimateMinutes: Int64?,
        createdAt: String,
        updatedAt: String,
        parent: String?,
        externalRef: String?
    ) {
        self.id = id
        self.title = title
        self.status = status
        self.priority = priority
        self.issueType = issueType
        self.assignee = assignee
        self.estimateMinutes = estimateMinutes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.parent = parent
        self.externalRef = externalRef

        self.shortAssignee = Issue.shortenAssignee(assignee)
        self.estimateDisplay = Issue.formatEstimate(estimateMinutes)
        self.createdDisplay = Issue.shortDate(createdAt)
        self.updatedDisplay = Issue.shortDate(updatedAt)
    }

    static func shortenAssignee(_ assignee: String) -> String {
        if let at = assignee.firstIndex(of: "@"), at != assignee.startIndex {
            return String(assignee[assignee.startIndex..<at])
        }
        return assignee
    }

    static func formatEstimate(_ minutes: Int64?) -> String {
        guard let mins = minutes else { return "" }
        let h = mins / 60
        let m = mins % 60
        if h > 0 && m > 0 { return "\(h)h\(m)m" }
        if h > 0 { return "\(h)h" }
        return "\(m)m"
    }

    /// Renders a stored timestamp as "MM-dd", matching formatDate() in model.go.
    /// The formatters are shared statics — allocating a DateFormatter costs far
    /// more than the parse itself.
    static func shortDate(_ s: String) -> String {
        let date = isoFractionalFormatter.date(from: s)
            ?? isoFormatter.date(from: s)
            ?? sqliteFormatter.date(from: s)
        if let date {
            return outputFormatter.string(from: date)
        }
        if s.count >= 10 {
            let start = s.index(s.startIndex, offsetBy: 5)
            let end = s.index(s.startIndex, offsetBy: 10)
            return String(s[start..<end])
        }
        return s
    }

    private static let isoFractionalFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let outputFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd"
        return f
    }()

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
