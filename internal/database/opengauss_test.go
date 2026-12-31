package database

import (
	"os"
	"strings"
	"testing"

	"github.com/Tencent/WeKnora/migrations"
	"github.com/stretchr/testify/require"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

// Use a fresh disposable database. The initialized schema is retained.
func TestOpenGaussBootstrap(t *testing.T) {
	dsn := os.Getenv("WEKNORA_OG_EMPTY_DSN")
	if dsn == "" {
		t.Skip("requires an empty disposable openGauss PG database")
	}
	db, err := gorm.Open(postgres.New(postgres.Config{DriverName: "opengauss", DSN: dsn}), &gorm.Config{})
	require.NoError(t, err)
	pool, err := db.DB()
	require.NoError(t, err)
	defer pool.Close()
	var count int
	require.NoError(t, pool.QueryRow("SELECT count(*) FROM pg_tables WHERE schemaname='public'").Scan(&count))
	require.Zero(t, count)
	require.Error(t, InitOpenGauss(db, false))
	require.NoError(t, db.Exec("CREATE TABLE bootstrap_guard (id integer)").Error)
	require.ErrorContains(t, InitOpenGauss(db, true), "nonempty")
	require.NoError(t, db.Exec("DROP TABLE bootstrap_guard").Error)
	// Force a failure after the extensions and first tables have been created.
	// Nothing from the failed bootstrap may survive the transaction.
	require.NoError(t, db.Exec("CREATE VIEW public.wiki_pages AS SELECT 1 AS id").Error)
	require.ErrorContains(t, InitOpenGauss(db, true), "apply migrations/opengauss.sql")
	require.NoError(t, pool.QueryRow("SELECT count(*) FROM pg_tables WHERE schemaname='public'").Scan(&count))
	require.Zero(t, count)
	require.NoError(t, db.Exec("DROP VIEW public.wiki_pages").Error)
	results := make(chan error, 4)
	for range cap(results) {
		go func() { results <- InitOpenGauss(db, true) }()
	}
	for range cap(results) {
		require.NoError(t, <-results)
	}
	require.NoError(t, InitOpenGauss(db, true))
	require.NoError(t, InitOpenGauss(db, false))
	checkOpenGaussImages(t, db)
	// Simulate the previous baseline and verify a failed upgrade rolls back
	// both the function and the version marker.
	require.NoError(t, db.Exec("UPDATE weknora_og_schema SET version=1").Error)
	require.NoError(t, db.Exec("DROP FUNCTION public.chunk_images_try_jsonb(text)").Error)
	require.ErrorContains(t, InitOpenGauss(db, false), "chunk_images_try_jsonb")
	require.NoError(t, db.Exec("DROP TRIGGER trg_chunk_images_delete ON public.chunks").Error)
	require.ErrorContains(t, InitOpenGauss(db, true), "image triggers")
	require.NoError(t, pool.QueryRow("SELECT count(*) FROM weknora_og_schema WHERE version=1 AND to_regprocedure('public.chunk_images_try_jsonb(text)') IS NULL").Scan(&count))
	require.Equal(t, 1, count)
	require.NoError(t, db.Exec(`CREATE TRIGGER trg_chunk_images_delete AFTER DELETE ON public.chunks
		FOR EACH ROW WHEN (old.image_info LIKE '[%') EXECUTE PROCEDURE chunk_images_sync()`).Error)
	for range cap(results) {
		go func() { results <- InitOpenGauss(db, true) }()
	}
	for range cap(results) {
		require.NoError(t, <-results)
	}
	require.NoError(t, InitOpenGauss(db, false))
	checkOpenGaussImages(t, db)
	require.NoError(t, db.Exec("INSERT INTO weknora_og_schema VALUES (3)").Error)
	require.ErrorContains(t, InitOpenGauss(db, true), "unsupported openGauss schema version")
	require.NoError(t, db.Exec("DELETE FROM weknora_og_schema WHERE version=3").Error)
	require.NoError(t, pool.QueryRow("SELECT count(*) FROM weknora_og_schema WHERE version=2").Scan(&count))
	require.Equal(t, 1, count)
}

func TestOpenGaussImageMigrationMatchesBaseline(t *testing.T) {
	require.Contains(t, migrations.OpenGaussSchema, strings.TrimSpace(migrations.OpenGaussChunkImages))
}

func checkOpenGaussImages(t *testing.T, db *gorm.DB) {
	t.Helper()
	tx := db.Begin()
	require.NoError(t, tx.Error)
	defer tx.Rollback()
	require.NoError(t, tx.Exec(`INSERT INTO chunks
		(id,knowledge_base_id,knowledge_id,tenant_id,content,chunk_index,start_at,end_at,image_info)
		VALUES ('img-check','kb','doc',1,'test',0,0,4,
		'[{"url":"a","caption":"caption","ocr_text":"ocr"},{"original_url":"b"}]')`).Error)
	check := func(where string, want int64) {
		t.Helper()
		var n int64
		require.NoError(t, tx.Table("chunk_images").Where("chunk_id='img-check' AND "+where).Count(&n).Error)
		require.Equal(t, want, n)
	}
	update := func(set string) {
		t.Helper()
		require.NoError(t, tx.Exec("UPDATE chunks SET "+set+" WHERE id='img-check'").Error)
	}
	check("image_index=0 AND caption='caption' AND ocr_text='ocr'", 1)
	check("image_index=1 AND image_key='b'", 1)
	update("is_enabled=false")
	check("is_enabled=false", 2)
	update("deleted_at=current_timestamp")
	check("true", 0)
	update("deleted_at=NULL")
	check("true", 2)
	update("image_info='[bad'")
	check("true", 0)
	update(`image_info='[{"url":"c"}]'`)
	check("image_key='c'", 1)
	require.NoError(t, tx.Exec("DELETE FROM chunks WHERE id='img-check'").Error)
	check("true", 0)
}
