// Package dialect provides lightweight GORM SQL dialect detection helpers.
package dialect

import (
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

// IsOpenGauss distinguishes the openGauss driver from other PostgreSQL connections.
func IsOpenGauss(db *gorm.DB) bool {
	if !IsPostgres(db) {
		return false
	}
	d, ok := db.Dialector.(*postgres.Dialector)
	return ok && d.DriverName == "opengauss"
}

const (
	// Postgres is the GORM dialector name for PostgreSQL.
	Postgres = "postgres"
	// SQLite is the GORM dialector name for SQLite.
	SQLite = "sqlite"
)

// Name returns the active GORM dialector name ("postgres", "sqlite", ...),
// or an empty string if db or its dialector is nil.
func Name(db *gorm.DB) string {
	if db == nil || db.Config == nil || db.Dialector == nil {
		return ""
	}
	return db.Name()
}

// IsPostgres reports whether db uses the PostgreSQL GORM dialector.
func IsPostgres(db *gorm.DB) bool {
	return Name(db) == Postgres
}

// IsSQLite reports whether db uses the SQLite GORM dialector.
func IsSQLite(db *gorm.DB) bool {
	return Name(db) == SQLite
}
