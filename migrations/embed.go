// Package migrations embeds PostgreSQL, SQLite and openGauss schemas.
package migrations

import "embed"

// VersionedFS embeds PostgreSQL versioned migration SQL files.
//
//go:embed versioned/*.sql
var VersionedFS embed.FS

// SQLiteFS embeds SQLite migration SQL files.
//
//go:embed sqlite/*.sql
var SQLiteFS embed.FS

// OpenGaussSchema is the baseline for a dedicated PG-compatible database.
//
//go:embed opengauss.sql
var OpenGaussSchema string

// OpenGaussChunkImages repairs the missing image parser in version 1.
//
//go:embed opengauss/000002_chunk_images.up.sql
var OpenGaussChunkImages string
