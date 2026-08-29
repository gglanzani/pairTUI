import Foundation

/// "" means "no filter" (the "all" option), matching Filters in db.go.
struct Filters: Equatable {
    var status: String = "open"
    var priority: String = ""
    var type: String = ""
    var search: String = ""
}

enum SortColumn: String, CaseIterable, Identifiable {
    case updated, created, priority, title, status, type, assignee, estimate, parent

    var id: String { rawValue }

    var label: String {
        switch self {
        case .updated: return "Updated"
        case .created: return "Created"
        case .priority: return "Priority"
        case .title: return "Title"
        case .status: return "Status"
        case .type: return "Type"
        case .assignee: return "Assignee"
        case .estimate: return "Estimate"
        case .parent: return "Parent"
        }
    }
}

struct Sort: Equatable {
    var column: SortColumn = .updated
    var descending: Bool = true
}

/// Editable fields for an issue, matching EditData in db.go.
struct EditData: Equatable {
    var id: String = ""
    var title: String = ""
    var priority: String = "p2"
    var type: String = "task"
    var assignee: String = ""
    var estimate: String = "" // minutes as string; blank = NULL
    var notes: String = ""
    var parent: String = ""
    var body: String = ""
}

let priorityOptions = ["p0", "p1", "p2", "p3"]
let typeOptions = ["task", "bug", "feature", "decision"]
