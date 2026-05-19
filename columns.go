package main

import (
	"encoding/json"
	"os"
	"path/filepath"
)

type ColumnDef struct {
	Key     string `json:"key"`
	Label   string `json:"label"`
	Width   int    `json:"width"`
	Enabled bool   `json:"enabled"`
	Flex    bool   `json:"flex"` // true = takes remaining width
}

var allColumns = []ColumnDef{
	{Key: "id", Label: "ID", Width: 18, Enabled: false},
	{Key: "title", Label: "Title", Width: 0, Enabled: true, Flex: true},
	{Key: "status", Label: "Status", Width: 10, Enabled: true},
	{Key: "priority", Label: "Pri", Width: 6, Enabled: true},
	{Key: "type", Label: "Type", Width: 10, Enabled: true},
	{Key: "assignee", Label: "Assignee", Width: 15, Enabled: true},
	{Key: "estimate", Label: "Est", Width: 6, Enabled: false},
	{Key: "created", Label: "Created", Width: 11, Enabled: false},
	{Key: "updated", Label: "Updated", Width: 11, Enabled: true},
	{Key: "parent", Label: "Parent", Width: 18, Enabled: false},
	{Key: "external_ref", Label: "Ext Ref", Width: 12, Enabled: false},
}

type columnConfig struct {
	Columns []struct {
		Key     string `json:"key"`
		Enabled bool   `json:"enabled"`
	} `json:"columns"`
}

func configPath() string {
	dir, _ := os.UserConfigDir()
	return filepath.Join(dir, "pairtui", "columns.json")
}

func loadColumns() []ColumnDef {
	cols := copyDefaults()
	data, err := os.ReadFile(configPath())
	if err != nil {
		return cols
	}
	var cfg columnConfig
	if err := json.Unmarshal(data, &cfg); err != nil {
		return cols
	}
	for _, saved := range cfg.Columns {
		for i, c := range cols {
			if c.Key == saved.Key {
				cols[i].Enabled = saved.Enabled
				break
			}
		}
	}
	return cols
}

func saveColumns(cols []ColumnDef) {
	path := configPath()
	_ = os.MkdirAll(filepath.Dir(path), 0755)
	type row struct {
		Key     string `json:"key"`
		Enabled bool   `json:"enabled"`
	}
	var cfg columnConfig
	for _, c := range cols {
		cfg.Columns = append(cfg.Columns, struct {
			Key     string `json:"key"`
			Enabled bool   `json:"enabled"`
		}{c.Key, c.Enabled})
	}
	data, _ := json.MarshalIndent(cfg, "", "  ")
	_ = os.WriteFile(path, data, 0644)
}

func copyDefaults() []ColumnDef {
	out := make([]ColumnDef, len(allColumns))
	copy(out, allColumns)
	return out
}
