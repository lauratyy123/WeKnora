package postgres

import (
	"context"
	"fmt"
	"os"
	"testing"
	"time"

	"github.com/Tencent/WeKnora/internal/types"
	"github.com/stretchr/testify/require"
	pg "gorm.io/driver/postgres"
	"gorm.io/gorm"
)

// Use a fresh, disposable database initialized from migrations/opengauss.sql.
func TestOpenGaussAutoHNSW(t *testing.T) {
	dsn := os.Getenv("WEKNORA_OG_HNSW_DSN")
	if dsn == "" {
		t.Skip("requires WEKNORA_OG_HNSW_DSN")
	}
	db, err := gorm.Open(pg.New(pg.Config{DriverName: "opengauss", DSN: dsn}), &gorm.Config{})
	require.NoError(t, err)
	pool, err := db.DB()
	require.NoError(t, err)
	defer pool.Close()
	ctx := context.Background()
	newRepo := func(db *gorm.DB) *pgRepository {
		return NewPostgresRetrieveEngineRepository(db).(*pgRepository)
	}
	t.Setenv("AUTO_MIGRATE", "false")
	require.False(t, newRepo(db).autoIndex)
	t.Setenv("AUTO_MIGRATE", "true")
	t.Setenv("WEKNORA_OPENGAUSS_AUTO_HNSW", "false")
	require.False(t, newRepo(db).autoIndex)
	t.Setenv("WEKNORA_OPENGAUSS_AUTO_HNSW", "true")
	repo := newRepo(db)
	require.True(t, repo.autoIndex)
	count := func(dim int) int {
		var n int
		require.NoError(t, db.Raw(`SELECT count(*) FROM pg_index WHERE
			indrelid='public.embeddings'::regclass AND indisvalid
			AND pg_get_indexdef(indexrelid,1,true)=?`, fmt.Sprintf("(embedding::halfvec(%d))", dim)).Scan(&n).Error)
		return n
	}
	for _, dim := range []int{768, 1536, 2048, 384} {
		require.Zero(t, count(dim), "use a fresh test database")
	}
	require.NoError(t, repo.createOpenGaussHNSW(ctx, 1024))
	require.Equal(t, 1, count(1024))
	tx := db.Begin()
	require.NoError(t, tx.Error)
	defer tx.Rollback()
	require.False(t, newRepo(tx).autoIndex)
	require.NoError(t, tx.Exec("SELECT pg_advisory_xact_lock(?, ?)", hnswAdvisoryLockKey, 384).Error)
	require.ErrorContains(t, newRepo(db).createOpenGaussHNSW(ctx, 384), "another session")
	require.NoError(t, tx.Exec("LOCK TABLE embeddings IN ROW EXCLUSIVE MODE").Error)
	deadline, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	require.Error(t, repo.createOpenGaussHNSW(deadline, 768))
	require.NoError(t, deadline.Err())
	require.NoError(t, tx.Rollback().Error)
	// Independent repositories share only database locks, not the process cache.
	start := make(chan struct{})
	done := make(chan error, 4)
	for i := 0; i < cap(done); i++ {
		peer := newRepo(db)
		go func() {
			<-start
			done <- peer.createOpenGaussHNSW(ctx, 384)
		}()
	}
	close(start)
	for i := 0; i < cap(done); i++ {
		if err := <-done; err != nil {
			require.ErrorContains(t, err, "another session")
		}
	}
	require.Equal(t, 1, count(384))
	vec := func(n int) []float32 {
		v := make([]float32, n)
		v[0] = 1
		return v
	}
	row := func(id string) *types.IndexInfo {
		return &types.IndexInfo{ChunkID: id, SourceID: id, KnowledgeID: id, KnowledgeBaseID: "hnsw-test",
			Content: "test", IsEnabled: true, SourceType: types.ChunkSourceType}
	}
	data := map[string]any{"embedding": map[string][]float32{"v768": vec(768), "v1536": vec(1536)}}
	require.NoError(t, repo.Save(ctx, row("v768"), data))
	wait := func(dim int) {
		require.Eventually(t, func() bool { return count(dim) == 1 }, 15*time.Second, 50*time.Millisecond)
	}
	wait(768)
	require.NoError(t, repo.BatchSave(ctx, []*types.IndexInfo{row("v768"), row("v1536")}, data))
	wait(1536)
	p := types.RetrieveParams{Embedding: vec(2048), TopK: 5, KnowledgeBaseIDs: []string{"hnsw-test"}}
	_, err = repo.VectorRetrieve(ctx, p)
	require.NoError(t, err)
	wait(2048)
	require.NoError(t, db.Exec(`INSERT INTO chunks
		(id,knowledge_base_id,knowledge_id,tenant_id,content,chunk_index,start_at,end_at)
		VALUES ('v768','hnsw-test','v768',1,'test',0,0,4),('v1536','hnsw-test','v1536',1,'test',0,0,4)`).Error)
	for _, dim := range []int{768, 1536} {
		p.Embedding = vec(dim)
		hits, err := repo.VectorRetrieve(ctx, p)
		require.NoError(t, err)
		require.Len(t, hits, 1)
		require.Len(t, hits[0].Results, 1)
		require.Equal(t, fmt.Sprintf("v%d", dim), hits[0].Results[0].ChunkID)
	}
	require.NoError(t, newRepo(db).createOpenGaussHNSW(ctx, 768))
	require.Equal(t, 1, count(768))
}
