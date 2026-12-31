package database

import (
	"context"
	"database/sql"
	"fmt"
	"time"

	_ "gitcode.com/opengauss/openGauss-connector-go-pq"
	"github.com/Tencent/WeKnora/migrations"
	"gorm.io/gorm"
)

// InitOpenGauss never runs PostgreSQL migrations. Externally managed databases
// are checked without writing to them. A nonempty database is never adopted.
func InitOpenGauss(db *gorm.DB, auto bool) error {
	pool, err := db.DB()
	if err != nil {
		return err
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()
	tx, err := pool.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	var mode, encoding, schema string
	if err := tx.QueryRowContext(ctx, "SELECT current_setting('sql_compatibility'), current_setting('server_encoding'), current_schema()").
		Scan(&mode, &encoding, &schema); err != nil {
		return err
	}
	if mode != "PG" || encoding != "UTF8" || schema != "public" {
		return fmt.Errorf("expected PG/UTF8/public, found %s/%s/%s", mode, encoding, schema)
	}
	if auto {
		if err := bootstrapOpenGauss(ctx, tx); err != nil {
			return err
		}
	}
	var ready bool
	if err := tx.QueryRowContext(ctx, `SELECT
		to_regclass('public.users') IS NOT NULL AND to_regclass('public.tenants') IS NOT NULL
		AND to_regclass('public.knowledge_bases') IS NOT NULL AND to_regclass('public.chunks') IS NOT NULL
		AND to_regclass('public.embeddings') IS NOT NULL
		AND to_regclass('public.embeddings_content_bm25') IS NOT NULL
		AND (SELECT count(*) FROM pg_extension WHERE extname IN ('uuid-ossp','pg_trgm')) = 2`).Scan(&ready); err != nil {
		return err
	}
	if !ready {
		return fmt.Errorf("missing core tables, BM25 index or required extensions; see migrations/opengauss.md")
	}
	if err := tx.QueryRowContext(ctx, `SELECT EXISTS (
		SELECT 1 FROM pg_proc WHERE oid = to_regprocedure('public.chunk_images_try_jsonb(text)')
		AND prorettype = 'jsonb'::regtype
	)`).Scan(&ready); err != nil {
		return err
	}
	if !ready {
		return fmt.Errorf("missing or incompatible chunk_images_try_jsonb(text); see migrations/opengauss/000002_chunk_images.up.sql")
	}
	if err := tx.QueryRowContext(ctx, `SELECT to_regclass('public.chunk_images') IS NOT NULL AND
		(SELECT count(*) FROM pg_trigger WHERE tgrelid = 'public.chunks'::regclass
		 AND tgfoid = to_regprocedure('public.chunk_images_sync()') AND tgenabled IN ('O','A')
		 AND tgname IN ('trg_chunk_images_insert','trg_chunk_images_update','trg_chunk_images_delete')) = 3`).Scan(&ready); err != nil {
		return err
	}
	if !ready {
		return fmt.Errorf("missing chunk_images table or enabled chunk image triggers; see migrations/opengauss.md")
	}
	return tx.Commit()
}

func bootstrapOpenGauss(ctx context.Context, tx *sql.Tx) error {
	// Serialize replicas before inspecting the schema. The transaction releases
	// this lock on either commit or rollback, including connection loss.
	if _, err := tx.ExecContext(ctx, "SELECT pg_advisory_xact_lock(174217, 208)"); err != nil {
		return err
	}
	var managed, occupied bool
	if err := tx.QueryRowContext(ctx, `SELECT to_regclass('public.weknora_og_schema') IS NOT NULL,
		EXISTS (SELECT 1 FROM pg_tables WHERE schemaname='public')`).Scan(&managed, &occupied); err != nil {
		return err
	}
	if managed {
		var version int
		if err := tx.QueryRowContext(ctx, "SELECT max(version) FROM public.weknora_og_schema").Scan(&version); err != nil {
			return err
		}
		switch version {
		case 1:
			if _, err := tx.ExecContext(ctx, migrations.OpenGaussChunkImages); err != nil {
				return fmt.Errorf("upgrade openGauss chunk images: %w", err)
			}
			_, err := tx.ExecContext(ctx, "UPDATE public.weknora_og_schema SET version=2 WHERE version=1")
			return err
		case 2:
			return nil
		default:
			return fmt.Errorf("unsupported openGauss schema version %d", version)
		}
	}
	if occupied {
		return fmt.Errorf("refusing to initialize a nonempty openGauss database; use AUTO_MIGRATE=false for externally managed schemas")
	}
	if _, err := tx.ExecContext(ctx, migrations.OpenGaussSchema); err != nil {
		return fmt.Errorf("apply migrations/opengauss.sql: %w", err)
	}
	_, err := tx.ExecContext(ctx, `CREATE TABLE public.weknora_og_schema (version integer PRIMARY KEY);
		INSERT INTO public.weknora_og_schema VALUES (2)`)
	return err
}
