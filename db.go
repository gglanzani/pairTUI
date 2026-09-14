package main

import (
	"database/sql"
	"fmt"
	"strings"
	"time"
)

type Issue struct {
	ID              string
	Title           string
	Status          string
	Priority        string
	IssueType       string
	Assignee        string
	EstimateMinutes sql.NullInt64
	CreatedAt       string
	UpdatedAt       string
	Parent          sql.NullString
	ExternalRef     sql.NullString
	Body            string
}

func (i Issue) Cell(key string) string {
	switch key {
	case "id":
		return i.ID
	case "title":
		return i.Title
	case "status":
		return i.Status
	case "priority":
		return i.Priority
	case "type":
		return i.IssueType
	case "assignee":
		return shortEmail(i.Assignee)
	case "estimate":
		if i.EstimateMinutes.Valid {
			h := i.EstimateMinutes.Int64 / 60
			m := i.EstimateMinutes.Int64 % 60
			if h > 0 && m > 0 {
				return fmt.Sprintf("%dh%dm", h, m)
			} else if h > 0 {
				return fmt.Sprintf("%dh", h)
			}
			return fmt.Sprintf("%dm", m)
		}
		return ""
	case "created":
		return formatDate(i.CreatedAt)
	case "updated":
		return formatDate(i.UpdatedAt)
	case "parent":
		if i.Parent.Valid {
			return i.Parent.String
		}
		return ""
	case "external_ref":
		if i.ExternalRef.Valid {
			return i.ExternalRef.String
		}
		return ""
	}
	return ""
}

func shortEmail(email string) string {
	if idx := strings.Index(email, "@"); idx > 0 {
		return email[:idx]
	}
	return email
}

func formatDate(s string) string {
	formats := []string{
		time.RFC3339,
		"2006-01-02T15:04:05Z",
		"2006-01-02 15:04:05",
		"2006-01-02",
	}
	for _, f := range formats {
		if t, err := time.Parse(f, s); err == nil {
			return t.Format("01-02")
		}
	}
	if len(s) >= 5 {
		return s[5:10]
	}
	return s
}

type Filters struct {
	Status   string
	Priority string
	Type     string
	Search   string
}

type Sort struct {
	Column string
	Desc   bool
}

func fetchIssues(db *sql.DB, filters Filters, sort Sort) ([]Issue, error) {
	var conditions []string
	var args []any

	if filters.Status != "" {
		conditions = append(conditions, "i.status = ?")
		args = append(args, filters.Status)
	}
	if filters.Priority != "" {
		conditions = append(conditions, "i.priority = ?")
		args = append(args, filters.Priority)
	}
	if filters.Type != "" {
		conditions = append(conditions, "i.issue_type = ?")
		args = append(args, filters.Type)
	}
	if filters.Search != "" {
		conditions = append(conditions, "i.id IN (SELECT issue_id FROM issues_fts WHERE issues_fts MATCH ?)")
		args = append(args, filters.Search+"*")
	}

	where := ""
	if len(conditions) > 0 {
		where = "WHERE " + strings.Join(conditions, " AND ")
	}

	orderCol := "i.updated_at"
	switch sort.Column {
	case "id":
		orderCol = "i.id"
	case "title":
		orderCol = "i.title COLLATE NOCASE"
	case "status":
		orderCol = "i.status"
	case "priority":
		orderCol = "i.priority"
	case "type":
		orderCol = "i.issue_type"
	case "assignee":
		orderCol = "COALESCE(i.assignee, '')"
	case "estimate":
		orderCol = "i.estimate_minutes"
	case "created":
		orderCol = "i.created_at"
	case "updated":
		orderCol = "i.updated_at"
	case "parent":
		orderCol = "COALESCE(i.parent, '')"
	}
	dir := "DESC"
	if !sort.Desc {
		dir = "ASC"
	}

	query := fmt.Sprintf(`
		SELECT i.id, i.title, i.status, i.priority, i.issue_type,
		       COALESCE(i.assignee, ''), i.estimate_minutes,
		       i.created_at, i.updated_at, i.parent, i.external_ref,
		       COALESCE(i.body, '')
		FROM issues i
		%s
		ORDER BY %s %s
		LIMIT 5000
	`, where, orderCol, dir)

	rows, err := db.Query(query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var issues []Issue
	for rows.Next() {
		var iss Issue
		if err := rows.Scan(
			&iss.ID, &iss.Title, &iss.Status, &iss.Priority, &iss.IssueType,
			&iss.Assignee, &iss.EstimateMinutes,
			&iss.CreatedAt, &iss.UpdatedAt, &iss.Parent, &iss.ExternalRef,
			&iss.Body,
		); err != nil {
			return nil, err
		}
		issues = append(issues, iss)
	}
	return issues, rows.Err()
}

type EditData struct {
	ID       string
	Title    string
	Priority string
	Type     string
	Assignee string
	Estimate string // minutes as string, blank = NULL
	Notes    string
	Parent   string
	Body     string
}

func fetchIssueForEdit(db *sql.DB, id string) (EditData, error) {
	var d EditData
	var est sql.NullInt64
	var notes, parent, assignee sql.NullString
	err := db.QueryRow(`
		SELECT id, title, priority, issue_type,
		       assignee, estimate_minutes, notes, parent, body
		FROM issues WHERE id = ?
	`, id).Scan(&d.ID, &d.Title, &d.Priority, &d.Type,
		&assignee, &est, &notes, &parent, &d.Body)
	if err != nil {
		return d, err
	}
	if assignee.Valid {
		d.Assignee = assignee.String
	}
	if est.Valid {
		d.Estimate = fmt.Sprintf("%d", est.Int64)
	}
	if notes.Valid {
		d.Notes = notes.String
	}
	if parent.Valid {
		d.Parent = parent.String
	}
	return d, nil
}

func saveIssue(db *sql.DB, d EditData) error {
	var est any
	if d.Estimate != "" {
		var v int64
		fmt.Sscan(d.Estimate, &v)
		est = v
	}
	_, err := db.Exec(`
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
	`, d.Title, d.Priority, d.Type, d.Assignee, est, d.Notes, d.Parent, d.Body, d.ID)
	return err
}

func fetchDistinctAssignees(db *sql.DB) ([]string, error) {
	rows, err := db.Query(`
		SELECT DISTINCT assignee FROM issues
		WHERE assignee IS NOT NULL AND assignee != ''
		ORDER BY assignee COLLATE NOCASE
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []string
	for rows.Next() {
		var a string
		if err := rows.Scan(&a); err != nil {
			return nil, err
		}
		out = append(out, a)
	}
	return out, rows.Err()
}

func saveAssigneeField(db *sql.DB, id, assignee string) error {
	_, err := db.Exec(`
		UPDATE issues SET assignee = NULLIF(?, ''), updated_at = datetime('now')
		WHERE id = ?
	`, assignee, id)
	return err
}

func toggleIssueStatus(db *sql.DB, id string) (string, error) {
	_, err := db.Exec(`
		UPDATE issues
		SET status    = CASE WHEN status = 'open' THEN 'closed' ELSE 'open' END,
		    updated_at = datetime('now'),
		    closed_at  = CASE WHEN status = 'open' THEN datetime('now') ELSE NULL END
		WHERE id = ?
	`, id)
	if err != nil {
		return "", err
	}
	var newStatus string
	err = db.QueryRow("SELECT status FROM issues WHERE id = ?", id).Scan(&newStatus)
	return newStatus, err
}
