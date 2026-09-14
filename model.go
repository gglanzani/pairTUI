package main

import (
	"database/sql"
	"fmt"
	"os"
	"os/exec"
	"strings"
	"unicode/utf8"

	"github.com/charmbracelet/bubbles/table"
	"github.com/charmbracelet/bubbles/textinput"
	"github.com/charmbracelet/bubbles/viewport"
	tea "github.com/charmbracelet/bubbletea"
	"github.com/charmbracelet/lipgloss"
)

type viewState int

const (
	viewTable    viewState = iota
	viewSearch             // search input active
	viewColumns            // column toggle overlay
	viewHelp               // help screen
	viewEdit               // edit form
	viewAssignee           // quick assignee picker
)

// messages
type refreshMsg struct{ issues []Issue }
type toggleResult struct {
	issues    []Issue
	issueID   string
	newStatus string
}
type saveResult struct {
	issues  []Issue
	issueID string
}
type editOpenMsg struct{ data EditData }
type editorResult struct{ body string }
type errMsg struct{ err error }

// edit form ---------------------------------------------------------------

type efKind int

const (
	efText efKind = iota
	efEnum
	efNumber
	efEditor // multiline - opens $EDITOR
)

type editField struct {
	label   string
	dbKey   string
	kind    efKind
	input   textinput.Model
	options []string
	optIdx  int
	value   string // raw value for efEditor fields
}

type editForm struct {
	issueID string
	cursor  int
	fields  []editField
	editing bool // true when a text/number field is active for typing
}

func newEditForm(d EditData) *editForm {
	mkText := func(label, dbKey, val string, limit int) editField {
		ti := textinput.New()
		ti.SetValue(val)
		ti.CharLimit = limit
		ti.Width = 50
		return editField{label: label, dbKey: dbKey, kind: efText, input: ti}
	}
	mkNum := func(label, dbKey, val string) editField {
		ti := textinput.New()
		ti.SetValue(val)
		ti.CharLimit = 6
		ti.Width = 10
		return editField{label: label, dbKey: dbKey, kind: efNumber, input: ti}
	}
	mkEnum := func(label, dbKey string, options []string, current string) editField {
		idx := 0
		for i, o := range options {
			if o == current {
				idx = i
				break
			}
		}
		return editField{label: label, dbKey: dbKey, kind: efEnum, options: options, optIdx: idx}
	}

	mkEditor := func(label, dbKey, val string) editField {
		return editField{label: label, dbKey: dbKey, kind: efEditor, value: val}
	}

	f := &editForm{issueID: d.ID}
	f.fields = []editField{
		mkText("Title", "title", d.Title, 200),
		mkEnum("Priority", "priority", []string{"p0", "p1", "p2", "p3"}, d.Priority),
		mkEnum("Type", "type", []string{"task", "bug", "feature", "decision"}, d.Type),
		mkText("Assignee", "assignee", d.Assignee, 100),
		mkNum("Estimate", "estimate", d.Estimate),
		mkText("Parent", "parent", d.Parent, 30),
		mkText("Notes", "notes", d.Notes, 500),
		mkEditor("Body", "body", d.Body),
	}
	return f
}

func (f *editForm) focusActive() tea.Cmd {
	for i := range f.fields {
		if f.fields[i].kind == efText || f.fields[i].kind == efNumber {
			f.fields[i].input.Blur()
		}
	}
	if !f.editing {
		return nil
	}
	cur := &f.fields[f.cursor]
	if cur.kind == efText || cur.kind == efNumber {
		return cur.input.Focus()
	}
	return nil
}

func (f *editForm) toEditData() EditData {
	d := EditData{ID: f.issueID}
	for _, field := range f.fields {
		switch field.dbKey {
		case "title":
			d.Title = field.input.Value()
		case "priority":
			d.Priority = field.options[field.optIdx]
		case "type":
			d.Type = field.options[field.optIdx]
		case "assignee":
			d.Assignee = field.input.Value()
		case "estimate":
			d.Estimate = field.input.Value()
		case "parent":
			d.Parent = field.input.Value()
		case "notes":
			d.Notes = field.input.Value()
		case "body":
			d.Body = field.value
		}
	}
	return d
}

var (
	styleHeader   = lipgloss.NewStyle().Bold(true).Foreground(lipgloss.Color("99"))
	styleDim      = lipgloss.NewStyle().Foreground(lipgloss.Color("241"))
	styleActive   = lipgloss.NewStyle().Foreground(lipgloss.Color("205")).Bold(true)
	styleSuccess  = lipgloss.NewStyle().Foreground(lipgloss.Color("46"))
	styleError    = lipgloss.NewStyle().Foreground(lipgloss.Color("196"))
	styleSelected = lipgloss.NewStyle().Background(lipgloss.Color("57")).Foreground(lipgloss.Color("255"))
)

func styledCell(key, val string) string {
	switch key {
	case "status":
		switch val {
		case "open":
			return "> open"
		case "closed":
			return "- done"
		}
		return val
	default:
		return val
	}
}

func truncate(s string, w int) string {
	if w <= 0 {
		return ""
	}
	if utf8.RuneCountInString(s) <= w {
		return s
	}
	runes := []rune(s)
	return string(runes[:w-1]) + "~"
}

type Model struct {
	db          *sql.DB
	issues      []Issue
	table       table.Model
	searchInput textinput.Model
	preview     viewport.Model
	showPreview bool
	state       viewState
	columns     []ColumnDef
	filters     Filters
	sort        Sort
	width       int
	height      int
	statusLine  string
	colCursor   int
	edit        *editForm

	lastToggledID string

	// cycling state
	statusOptions   []string
	priorityOptions []string
	typeOptions     []string
	statusIdx       int
	priorityIdx     int
	typeIdx         int
	sortKeys        []string
	sortIdx         int

	// quick assignee picker
	assigneeInput    textinput.Model
	assigneeIssueID  string
	allAssignees     []string
	assigneeMatches  []string
	assigneeSugIdx   int // -1 = none selected
}

func newModel(db *sql.DB) (*Model, error) {
	ti := textinput.New()
	ti.Placeholder = "search..."
	ti.CharLimit = 100

	ts := table.DefaultStyles()
	ts.Header = ts.Header.
		BorderStyle(lipgloss.ASCIIBorder()).
		BorderForeground(lipgloss.Color("240")).
		BorderBottom(true).
		Bold(true)
	ts.Selected = ts.Selected.
		Foreground(lipgloss.Color("229")).
		Background(lipgloss.Color("57")).
		Bold(false)

	m := &Model{
		db:              db,
		searchInput:     ti,
		columns:         loadColumns(),
		sort:            Sort{Column: "updated", Desc: true},
		filters:         Filters{Status: "open"},
		statusOptions:   []string{"open", "closed", ""},
		priorityOptions: []string{"", "p0", "p1", "p2", "p3"},
		typeOptions:     []string{"", "task", "bug", "feature", "decision"},
		statusIdx:       0, // start on "open"
		sortKeys:        []string{"updated", "created", "priority", "title", "status", "type", "assignee", "estimate"},
	}

	issues, err := fetchIssues(db, m.filters, m.sort)
	if err != nil {
		return nil, err
	}
	m.issues = issues
	return m, nil
}

func (m *Model) Init() tea.Cmd {
	return nil
}

func (m *Model) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	switch msg := msg.(type) {
	case tea.WindowSizeMsg:
		m.width = msg.Width
		m.height = msg.Height
		m.rebuildTable()
		return m, nil

	case refreshMsg:
		selectedID := m.selectedID()
		m.issues = msg.issues
		m.rebuildTable()
		m.restoreCursor(selectedID)
		m.updatePreview()
		return m, nil

	case toggleResult:
		m.statusLine = styleSuccess.Render(fmt.Sprintf("+ %s -> %s (u to undo)", msg.issueID, msg.newStatus))
		m.lastToggledID = msg.issueID
		m.issues = msg.issues
		m.rebuildTable()
		m.restoreCursor(msg.issueID)
		m.updatePreview()
		return m, nil

	case assigneesLoadedMsg:
		ti := textinput.New()
		ti.SetValue(msg.assignee)
		ti.CharLimit = 100
		ti.Width = 50
		m.assigneeInput = ti
		m.assigneeIssueID = msg.issueID
		m.allAssignees = msg.assignees
		m.assigneeMatches = make([]string, 0, len(msg.assignees))
		m.filterAssigneeMatches(msg.assignee)
		m.assigneeSugIdx = -1
		m.state = viewAssignee
		return m, m.assigneeInput.Focus()

	case editOpenMsg:
		m.edit = newEditForm(msg.data)
		m.state = viewEdit
		return m, m.edit.focusActive()

	case saveResult:
		m.statusLine = styleSuccess.Render(fmt.Sprintf("+ %s saved", msg.issueID))
		m.issues = msg.issues
		m.rebuildTable()
		m.restoreCursor(msg.issueID)
		return m, nil

	case editorResult:
		if m.edit != nil {
			for i := range m.edit.fields {
				if m.edit.fields[i].dbKey == "body" {
					m.edit.fields[i].value = msg.body
					break
				}
			}
		}
		return m, nil

	case errMsg:
		m.statusLine = styleError.Render("error: " + msg.err.Error())
		return m, nil

	case tea.KeyMsg:
		switch m.state {
		case viewSearch:
			return m.updateSearch(msg)
		case viewColumns:
			return m.updateColumns(msg)
		case viewEdit:
			return m.updateEdit(msg)
		case viewHelp:
			m.state = viewTable
			return m, nil
		case viewAssignee:
			return m.updateAssignee(msg)
		default:
			return m.updateTable(msg)
		}
	}

	// pass non-key events (mouse, etc.) to table
	var cmd tea.Cmd
	m.table, cmd = m.table.Update(msg)
	return m, cmd
}

func (m *Model) updateTable(msg tea.KeyMsg) (tea.Model, tea.Cmd) {
	switch msg.String() {
	case "q", "ctrl+c":
		return m, tea.Quit

	case "c", "x":
		return m, m.cmdToggle()

	case "u":
		if m.lastToggledID == "" {
			return m, nil
		}
		id := m.lastToggledID
		m.lastToggledID = ""
		return m, m.cmdToggleID(id)

	case "e":
		return m, m.cmdOpenEdit()

	case "a":
		return m, m.cmdOpenAssignee()

	case "/":
		m.state = viewSearch
		m.searchInput.Focus()
		m.searchInput.SetValue("")
		return m, textinput.Blink

	case "f":
		m.statusIdx = (m.statusIdx + 1) % len(m.statusOptions)
		m.filters.Status = m.statusOptions[m.statusIdx]
		m.statusLine = ""
		return m, m.cmdRefresh()

	case "p":
		m.priorityIdx = (m.priorityIdx + 1) % len(m.priorityOptions)
		m.filters.Priority = m.priorityOptions[m.priorityIdx]
		m.statusLine = ""
		return m, m.cmdRefresh()

	case "t":
		m.typeIdx = (m.typeIdx + 1) % len(m.typeOptions)
		m.filters.Type = m.typeOptions[m.typeIdx]
		m.statusLine = ""
		return m, m.cmdRefresh()

	case "s":
		m.sortIdx = (m.sortIdx + 1) % len(m.sortKeys)
		m.sort.Column = m.sortKeys[m.sortIdx]
		m.statusLine = ""
		return m, m.cmdRefresh()

	case "S":
		m.sort.Desc = !m.sort.Desc
		m.statusLine = ""
		return m, m.cmdRefresh()

	case "d":
		m.showPreview = !m.showPreview
		m.rebuildTable()
		m.updatePreview()
		return m, nil

	case "ctrl+d":
		if m.showPreview {
			m.preview.HalfViewDown()
			return m, nil
		}

	case "ctrl+u":
		if m.showPreview {
			m.preview.HalfViewUp()
			return m, nil
		}

	case "C":
		m.state = viewColumns
		m.colCursor = 0
		return m, nil

	case "r":
		m.statusLine = ""
		return m, m.cmdRefresh()

	case "?":
		m.state = viewHelp
		return m, nil

	case "esc":
		if m.filters.Search != "" {
			m.filters.Search = ""
			m.searchInput.SetValue("")
			m.statusLine = ""
			return m, m.cmdRefresh()
		}
	}

	var cmd tea.Cmd
	m.table, cmd = m.table.Update(msg)
	m.updatePreview()
	return m, cmd
}

func (m *Model) updateSearch(msg tea.KeyMsg) (tea.Model, tea.Cmd) {
	switch msg.String() {
	case "enter":
		m.filters.Search = m.searchInput.Value()
		m.state = viewTable
		m.searchInput.Blur()
		return m, m.cmdRefresh()
	case "esc":
		m.state = viewTable
		m.searchInput.Blur()
		m.searchInput.SetValue("")
		m.filters.Search = ""
		return m, m.cmdRefresh()
	}
	var cmd tea.Cmd
	m.searchInput, cmd = m.searchInput.Update(msg)
	return m, cmd
}

func (m *Model) updateColumns(msg tea.KeyMsg) (tea.Model, tea.Cmd) {
	switch msg.String() {
	case "esc", "q", "C":
		m.state = viewTable
		saveColumns(m.columns)
		m.rebuildTable()
		return m, nil
	case "up", "k":
		if m.colCursor > 0 {
			m.colCursor--
		}
	case "down", "j":
		if m.colCursor < len(m.columns)-1 {
			m.colCursor++
		}
	case " ", "enter":
		if m.columns[m.colCursor].Key != "title" { // title is always on
			m.columns[m.colCursor].Enabled = !m.columns[m.colCursor].Enabled
		}
	}
	return m, nil
}

type assigneesLoadedMsg struct {
	issueID   string
	assignee  string
	assignees []string
}

func (m *Model) cmdOpenAssignee() tea.Cmd {
	cur := m.table.Cursor()
	if cur >= len(m.issues) {
		return nil
	}
	iss := m.issues[cur]
	db := m.db
	return func() tea.Msg {
		assignees, err := fetchDistinctAssignees(db)
		if err != nil {
			return errMsg{err}
		}
		return assigneesLoadedMsg{issueID: iss.ID, assignee: iss.Assignee, assignees: assignees}
	}
}

func (m *Model) filterAssigneeMatches(query string) {
	m.assigneeMatches = m.assigneeMatches[:0]
	if query == "" {
		for _, a := range m.allAssignees {
			m.assigneeMatches = append(m.assigneeMatches, a)
		}
	} else {
		lower := strings.ToLower(query)
		for _, a := range m.allAssignees {
			if strings.Contains(strings.ToLower(a), lower) {
				m.assigneeMatches = append(m.assigneeMatches, a)
			}
		}
	}
	m.assigneeSugIdx = -1
}

func (m *Model) updateAssignee(msg tea.KeyMsg) (tea.Model, tea.Cmd) {
	switch msg.String() {
	case "esc":
		m.state = viewTable
		m.assigneeInput.Blur()
		return m, nil

	case "enter":
		val := m.assigneeInput.Value()
		if m.assigneeSugIdx >= 0 && m.assigneeSugIdx < len(m.assigneeMatches) {
			val = m.assigneeMatches[m.assigneeSugIdx]
		}
		id := m.assigneeIssueID
		db := m.db
		filters := m.filters
		sort := m.sort
		m.state = viewTable
		m.assigneeInput.Blur()
		return m, func() tea.Msg {
			if err := saveAssigneeField(db, id, val); err != nil {
				return errMsg{err}
			}
			issues, err := fetchIssues(db, filters, sort)
			if err != nil {
				return errMsg{err}
			}
			return saveResult{issues: issues, issueID: id}
		}

	case "up", "ctrl+p":
		if m.assigneeSugIdx > 0 {
			m.assigneeSugIdx--
		} else if m.assigneeSugIdx == 0 {
			m.assigneeSugIdx = -1
		} else if len(m.assigneeMatches) > 0 {
			m.assigneeSugIdx = len(m.assigneeMatches) - 1
		}
		if m.assigneeSugIdx >= 0 {
			m.assigneeInput.SetValue(m.assigneeMatches[m.assigneeSugIdx])
		}
		return m, nil

	case "down", "ctrl+n":
		if m.assigneeSugIdx < len(m.assigneeMatches)-1 {
			m.assigneeSugIdx++
			m.assigneeInput.SetValue(m.assigneeMatches[m.assigneeSugIdx])
		}
		return m, nil
	}

	var cmd tea.Cmd
	m.assigneeInput, cmd = m.assigneeInput.Update(msg)
	m.filterAssigneeMatches(m.assigneeInput.Value())
	return m, cmd
}

func (m *Model) viewAssigneeOverlay() string {
	var b strings.Builder
	b.WriteString(styleHeader.Render("Assignee: "+m.assigneeIssueID) + "\n\n")
	b.WriteString("  " + m.assigneeInput.View() + "\n\n")

	const maxSuggestions = 8
	shown := m.assigneeMatches
	if len(shown) > maxSuggestions {
		shown = shown[:maxSuggestions]
	}
	if len(shown) > 0 {
		b.WriteString(styleDim.Render("  suggestions:") + "\n")
		for i, a := range shown {
			line := fmt.Sprintf("  %s", a)
			if i == m.assigneeSugIdx {
				b.WriteString(styleSelected.Render(line) + "\n")
			} else {
				b.WriteString(styleDim.Render(line) + "\n")
			}
		}
	}

	b.WriteString("\n" + styleDim.Render("  up/down: navigate   Enter: confirm   Esc: cancel"))
	return b.String()
}

func (m *Model) cmdOpenEdit() tea.Cmd {
	cur := m.table.Cursor()
	if cur >= len(m.issues) {
		return nil
	}
	id := m.issues[cur].ID
	db := m.db
	return func() tea.Msg {
		data, err := fetchIssueForEdit(db, id)
		if err != nil {
			return errMsg{err}
		}
		return editOpenMsg{data}
	}
}

func (m *Model) updateEdit(msg tea.KeyMsg) (tea.Model, tea.Cmd) {
	f := m.edit
	cur := &f.fields[f.cursor]

	switch msg.String() {
	case "esc":
		if f.editing {
			f.editing = false
			return m, f.focusActive()
		}
		m.state = viewTable
		m.edit = nil
		return m, nil

	case "enter":
		if f.editing {
			f.editing = false
			return m, f.focusActive()
		}
		switch cur.kind {
		case efEditor:
			return m, m.cmdOpenEditor()
		case efText, efNumber:
			f.editing = true
			return m, f.focusActive()
		}
		return m, nil

	case "ctrl+s":
		return m, m.cmdSaveEdit()

	case "tab", "down", "ctrl+n":
		f.editing = false
		f.cursor = (f.cursor + 1) % len(f.fields)
		return m, f.focusActive()

	case "shift+tab", "up", "ctrl+p":
		f.editing = false
		f.cursor = (f.cursor - 1 + len(f.fields)) % len(f.fields)
		return m, f.focusActive()

	case "j":
		if !f.editing {
			f.cursor = (f.cursor + 1) % len(f.fields)
			return m, f.focusActive()
		}

	case "k":
		if !f.editing {
			f.cursor = (f.cursor - 1 + len(f.fields)) % len(f.fields)
			return m, f.focusActive()
		}

	case "left":
		if cur.kind == efEnum {
			cur.optIdx = (cur.optIdx - 1 + len(cur.options)) % len(cur.options)
			return m, nil
		}

	case "right":
		if cur.kind == efEnum {
			cur.optIdx = (cur.optIdx + 1) % len(cur.options)
			return m, nil
		}

	case "h":
		if !f.editing && cur.kind == efEnum {
			cur.optIdx = (cur.optIdx - 1 + len(cur.options)) % len(cur.options)
			return m, nil
		}

	case "l":
		if !f.editing && cur.kind == efEnum {
			cur.optIdx = (cur.optIdx + 1) % len(cur.options)
			return m, nil
		}
	}

	// Forward character input to active text/number field only when editing.
	if f.editing && cur.kind != efEnum {
		var cmd tea.Cmd
		cur.input, cmd = cur.input.Update(msg)
		return m, cmd
	}
	return m, nil
}

func (m *Model) cmdOpenEditor() tea.Cmd {
	var body string
	for _, f := range m.edit.fields {
		if f.dbKey == "body" {
			body = f.value
			break
		}
	}

	tmp, err := os.CreateTemp("", "pairtui-*.md")
	if err != nil {
		return func() tea.Msg { return errMsg{err} }
	}
	tmp.WriteString(body)
	tmp.Close()
	tmpPath := tmp.Name()

	editor := os.Getenv("EDITOR")
	if editor == "" {
		editor = os.Getenv("VISUAL")
	}
	if editor == "" {
		editor = "vi"
	}

	cmd := exec.Command(editor, tmpPath)
	return tea.ExecProcess(cmd, func(err error) tea.Msg {
		defer os.Remove(tmpPath)
		if err != nil {
			return errMsg{err}
		}
		data, readErr := os.ReadFile(tmpPath)
		if readErr != nil {
			return errMsg{readErr}
		}
		return editorResult{body: string(data)}
	})
}

func (m *Model) cmdSaveEdit() tea.Cmd {
	data := m.edit.toEditData()
	db := m.db
	filters := m.filters
	sort := m.sort
	return func() tea.Msg {
		if err := saveIssue(db, data); err != nil {
			return errMsg{err}
		}
		issues, err := fetchIssues(db, filters, sort)
		if err != nil {
			return errMsg{err}
		}
		return saveResult{issues: issues, issueID: data.ID}
	}
}

func (m *Model) cmdToggle() tea.Cmd {
	cur := m.table.Cursor()
	if cur >= len(m.issues) {
		return nil
	}
	return m.cmdToggleID(m.issues[cur].ID)
}

func (m *Model) cmdToggleID(id string) tea.Cmd {
	db := m.db
	filters := m.filters
	sort := m.sort
	return func() tea.Msg {
		newStatus, err := toggleIssueStatus(db, id)
		if err != nil {
			return errMsg{err}
		}
		issues, err := fetchIssues(db, filters, sort)
		if err != nil {
			return errMsg{err}
		}
		return toggleResult{issues: issues, issueID: id, newStatus: newStatus}
	}
}

func (m *Model) cmdRefresh() tea.Cmd {
	filters := m.filters
	sort := m.sort
	db := m.db
	return func() tea.Msg {
		issues, err := fetchIssues(db, filters, sort)
		if err != nil {
			return errMsg{err}
		}
		return refreshMsg{issues}
	}
}

func (m *Model) selectedID() string {
	cur := m.table.Cursor()
	if cur < len(m.issues) {
		return m.issues[cur].ID
	}
	return ""
}

func (m *Model) restoreCursor(id string) {
	for i, iss := range m.issues {
		if iss.ID == id {
			m.table.SetCursor(i)
			return
		}
	}
}

func (m *Model) updatePreview() {
	if !m.showPreview || m.width == 0 {
		return
	}
	cur := m.table.Cursor()
	body := ""
	if cur < len(m.issues) {
		body = m.issues[cur].Body
	}
	if body == "" {
		body = styleDim.Render("(no description)")
	}
	m.preview.SetContent(lipgloss.NewStyle().Width(m.preview.Width).Render(body))
}

// rebuildTable recreates the table model from current issues + column config.
func (m *Model) rebuildTable() {
	if m.width == 0 {
		return
	}

	// Collect enabled columns and compute widths.
	var enabled []ColumnDef
	fixedWidth := 0
	for _, c := range m.columns {
		if !c.Enabled {
			continue
		}
		enabled = append(enabled, c)
		if !c.Flex {
			fixedWidth += c.Width
		}
	}
	// bubbles/table renders each cell with Padding(0,1) (+2 per col) and joins
	// columns with no separator, so per-column overhead is exactly 2.
	fixedWidth += 2 * len(enabled)

	flexWidth := m.width - fixedWidth
	if flexWidth < 10 {
		flexWidth = 10
	}

	// Build table.Column list.
	var tCols []table.Column
	for _, c := range enabled {
		w := c.Width
		if c.Flex {
			w = flexWidth
		}
		label := c.Label
		if c.Key == m.sort.Column {
			if m.sort.Desc {
				label += " v"
			} else {
				label += " ^"
			}
		}
		label = truncate(label, w)
		tCols = append(tCols, table.Column{Title: label, Width: w})
	}

	// Build rows.
	var rows []table.Row
	for _, iss := range m.issues {
		var row table.Row
		for _, c := range enabled {
			w := c.Width
			if c.Flex {
				w = flexWidth
			}
			val := iss.Cell(c.Key)
			val = truncate(val, w)
			val = styledCell(c.Key, val)
			row = append(row, val)
		}
		rows = append(rows, row)
	}

	ts := table.DefaultStyles()
	ts.Header = ts.Header.
		BorderStyle(lipgloss.ASCIIBorder()).
		BorderForeground(lipgloss.Color("240")).
		BorderBottom(true).
		Bold(true)
	ts.Selected = ts.Selected.
		Foreground(lipgloss.Color("229")).
		Background(lipgloss.Color("57")).
		Bold(false)

	available := m.height - 4 // header bar + status bar + table header border
	tableHeight := available
	previewHeight := 0
	if m.showPreview {
		previewHeight = available / 3
		if previewHeight < 3 {
			previewHeight = 3
		}
		tableHeight = available - previewHeight - 1 // -1 for divider line
		if tableHeight < 3 {
			tableHeight = 3
		}
	}
	m.preview = viewport.New(m.width, previewHeight)
	if tableHeight < 3 {
		tableHeight = 3
	}

	cur := m.table.Cursor()
	m.table = table.New(
		table.WithColumns(tCols),
		table.WithRows(rows),
		table.WithFocused(true),
		table.WithHeight(tableHeight),
		table.WithWidth(m.width),
		table.WithStyles(ts),
	)
	if cur < len(rows) {
		m.table.SetCursor(cur)
	}
}

func (m *Model) View() string {
	if m.width == 0 {
		return "Loading..."
	}

	switch m.state {
	case viewColumns:
		return m.viewColumns()
	case viewEdit:
		return m.viewEditForm()
	case viewHelp:
		return m.viewHelp()
	case viewAssignee:
		return m.viewAssigneeOverlay()
	}

	if m.showPreview {
		cur := m.table.Cursor()
		issueID := ""
		if cur < len(m.issues) {
			issueID = m.issues[cur].ID
		}
		divider := styleDim.Render(strings.Repeat("-", m.width))
		if issueID != "" {
			label := " " + issueID + " "
			divider = styleDim.Render("-"+label+strings.Repeat("-", m.width-2-len(label)))
		}
		return lipgloss.JoinVertical(lipgloss.Left,
			m.renderHeader(),
			m.table.View(),
			divider,
			m.preview.View(),
			m.renderStatus(),
		)
	}
	return lipgloss.JoinVertical(lipgloss.Left,
		m.renderHeader(),
		m.table.View(),
		m.renderStatus(),
	)
}

func (m *Model) renderHeader() string {
	label := func(v, active string) string {
		s := v
		if v == "" {
			s = "all"
		}
		if v == active {
			return styleActive.Render(s)
		}
		return styleDim.Render(s)
	}

	// Status filter
	statusParts := []string{"[f]"}
	for _, o := range m.statusOptions {
		statusParts = append(statusParts, label(o, m.filters.Status))
	}

	// Priority filter
	priParts := []string{"[p]"}
	for _, o := range m.priorityOptions {
		priParts = append(priParts, label(o, m.filters.Priority))
	}

	// Type filter
	typeParts := []string{"[t]"}
	for _, o := range m.typeOptions {
		typeParts = append(typeParts, label(o, m.filters.Type))
	}

	filterLine := strings.Join(statusParts, " ") + "   " +
		strings.Join(priParts, " ") + "   " +
		strings.Join(typeParts, " ")

	searchPart := styleDim.Render("[/] search")
	if m.state == viewSearch {
		searchPart = "[/] " + m.searchInput.View()
	} else if m.filters.Search != "" {
		searchPart = styleActive.Render(fmt.Sprintf("[/] %q", m.filters.Search))
	}

	return filterLine + "   " + searchPart
}

func (m *Model) renderStatus() string {
	count := fmt.Sprintf("%d issues", len(m.issues))

	dir := "desc"
	if !m.sort.Desc {
		dir = "asc"
	}
	sortInfo := styleDim.Render(fmt.Sprintf("[s] sort:%s  [S] %s", m.sort.Column, dir))

	hints := styleDim.Render("[c] close/reopen  [e] edit  [a] assignee  [d] body  [C] cols  [?] help  [q] quit")

	left := styleDim.Render(count) + "  " + sortInfo + "  " + hints
	if m.statusLine != "" {
		left = left + "  " + m.statusLine
	}
	return left
}

func (m *Model) viewEditForm() string {
	f := m.edit
	var b strings.Builder

	b.WriteString(styleHeader.Render("Edit: "+f.issueID) + "\n\n")

	for i, field := range f.fields {
		active := i == f.cursor
		labelStyle := styleDim
		if active {
			labelStyle = styleActive
		}

		label := fmt.Sprintf("  %-10s", field.label)
		b.WriteString(labelStyle.Render(label))

		switch field.kind {
		case efEnum:
			cur := field.options[field.optIdx]
			if active {
				b.WriteString(styleActive.Render("< " + cur + " >"))
			} else {
				b.WriteString(styleDim.Render("  " + cur + "  "))
			}
			b.WriteString("  ")
			for j, o := range field.options {
				if j == field.optIdx {
					continue
				}
				b.WriteString(styleDim.Render(o) + "  ")
			}
		case efEditor:
			preview := firstLine(field.value)
			preview = truncate(preview, 60)
			if preview == "" {
				preview = "(empty)"
			}
			if active {
				b.WriteString(styleActive.Render(preview))
				b.WriteString(styleDim.Render("  [Enter: open $EDITOR]"))
			} else {
				b.WriteString(styleDim.Render(preview))
			}
		default:
			b.WriteString(field.input.View())
			if field.dbKey == "estimate" {
				b.WriteString(styleDim.Render("  min"))
			}
			if active && !f.editing {
				b.WriteString(styleDim.Render("  [Enter to edit]"))
			}
		}
		b.WriteString("\n")
	}

	b.WriteString("\n")
	b.WriteString(styleDim.Render("  j/k/tab: navigate   Enter: edit field / stop editing   h/l: cycle option   ctrl+s: save   Esc: cancel"))
	return b.String()
}

func firstLine(s string) string {
	if idx := strings.IndexByte(s, '\n'); idx >= 0 {
		return strings.TrimSpace(s[:idx])
	}
	return strings.TrimSpace(s)
}

func (m *Model) viewColumns() string {
	var b strings.Builder
	b.WriteString(styleHeader.Render("Columns") + "\n\n")
	b.WriteString(styleDim.Render("  space/enter: toggle   j/k: move   esc/C: save & close") + "\n\n")

	for i, col := range m.columns {
		cursor := "  "
		if i == m.colCursor {
			cursor = "> "
		}
		check := "[ ]"
		if col.Enabled {
			check = "[x]"
		}
		note := ""
		if col.Key == "title" {
			note = " (always on)"
		}
		line := fmt.Sprintf("%s%s  %-14s%s", cursor, check, col.Label, note)
		if i == m.colCursor {
			b.WriteString(styleSelected.Render(line) + "\n")
		} else {
			b.WriteString(line + "\n")
		}
	}
	return b.String()
}

func (m *Model) viewHelp() string {
	return styleHeader.Render("Keyboard shortcuts") + "\n\n" + strings.TrimSpace(`
  Navigation
    j / down   move down one row
    k / up     move up one row
    g / G      jump to first / last row

  Actions
    c / x      close the selected issue (or reopen if already closed)
    u          undo the last close/reopen
    e          open edit form for the selected issue
    a          quick-edit assignee (with autocomplete)
    r          reload issues from the database

  Filters  (each key cycles to the next value and wraps around)
    f          filter by status:   open -> closed -> all
    p          filter by priority: all -> p0 -> p1 -> p2 -> p3
    t          filter by type:     all -> task -> bug -> feature -> decision
    esc        clear the active text search

  Search
    /          type a query, Enter to apply, Esc to cancel

  Sort
    s          change sort column
    S          switch between ascending and descending order

  Description preview
    d          show / hide the body of the selected issue below the table
    ctrl+d     scroll preview down half a page
    ctrl+u     scroll preview up half a page

  Columns
    C          open column picker  (space: show/hide   j/k: move   esc: close)

  ?            this help
  q            quit
`) + "\n\n" + styleDim.Render("Press any key to close.")
}
