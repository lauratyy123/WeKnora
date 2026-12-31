package service

import (
	"context"

	"github.com/Tencent/WeKnora/internal/application/repository/retriever/postgres"
	"github.com/Tencent/WeKnora/internal/application/service/retriever"
	"github.com/Tencent/WeKnora/internal/types"
	"github.com/google/uuid"
	pg "gorm.io/driver/postgres"
	"gorm.io/gorm"
	"os"
	"strings"
	"testing"
)

func TestOpenGaussRetrieval(t *testing.T) {
	dsn := os.Getenv("WEKNORA_OG_TEST_DSN")
	if dsn == "" {
		t.Skip("requires disposable openGauss database")
	}
	check := func(err error) {
		t.Helper()
		if err != nil {
			t.Fatal(err)
		}
	}
	db, e := gorm.Open(pg.New(pg.Config{DriverName: "opengauss", DSN: dsn}), &gorm.Config{})
	check(e)
	pool, e := db.DB()
	check(e)
	defer pool.Close()
	db = db.Begin()
	check(db.Error)
	defer db.Rollback()
	repo := postgres.NewPostgresRetrieveEngineRepository(db)
	engine := retriever.NewKVHybridRetrieveEngine(repo, types.PostgresRetrieverEngineType)
	ctx := context.Background()
	kb := uuid.NewString()[:26]
	id := func(s string) string { return kb + s }
	vec := func(x, y float32) []float32 { v := make([]float32, 1024); v[0], v[1] = x, y; return v }
	var rows []*types.IndexInfo
	vectors := map[string][]float32{}
	var ids []string
	for _, d := range []struct {
		name, text string
		x, y       float32
	}{
		{"a", "数据库向量检索与索引优化", 1, 0.2}, {"b", "数据库备份与恢复", 0.1, 1}, {"c", "相似度搜索加速", 1, 0}, {"d", "数据库向量检索", 1, 0}, {"e", "数据库向量检索", 1, 0}, {"f", "数据库向量检索", 1, 0}, {"g", "数据库向量检索", 1, 0}, {"h", "数据库向量检索", 1, 0},
	} {
		n := d.name
		r := &types.IndexInfo{ChunkID: id(n), SourceID: id(n), KnowledgeBaseID: kb, KnowledgeID: id(n), TagID: n, IsEnabled: n != "d", Content: d.text, SourceType: types.ChunkSourceType}
		if n == "e" {
			r.KnowledgeBaseID += "other"
		}
		if n == "g" {
			r.SourceID += "-q"
		}
		if n != "h" {
			check(db.Exec("insert into chunks(id,knowledge_base_id,knowledge_id,tenant_id,content,chunk_index,start_at,end_at) values(?,?,?,1,'test',0,0,4)", r.ChunkID, r.KnowledgeBaseID, r.KnowledgeID).Error)
		}
		if n == "f" {
			check(db.Exec("update chunks set deleted_at=current_timestamp where id=?", r.ChunkID).Error)
		}
		rows = append(rows, r)
		vectors[r.SourceID] = vec(d.x, d.y)
		ids = append(ids, r.ChunkID)
	}
	defer func() { check(repo.DeleteByChunkIDList(ctx, ids, 1024, "manual")) }()
	data := map[string]any{"embedding": vectors}
	check(repo.BatchSave(ctx, rows, data))
	check(repo.Save(ctx, rows[0], data))
	p := types.RetrieveParams{Query: "数据库 向量 检索", Embedding: vec(1, 0), KnowledgeBaseIDs: []string{kb}, ExcludeGeneratedQuestionKBIDs: []string{kb}, TopK: 3, Threshold: 0.8}
	search := func(k types.RetrieverType, want string) *types.RetrieveResult {
		t.Helper()
		p.RetrieverType = k
		results, err := engine.Retrieve(ctx, p)
		check(err)
		if len(results) != 1 {
			t.Fatalf("results %v", results)
		}
		got := ""
		for _, r := range results[0].Results {
			got += strings.TrimPrefix(r.ChunkID, kb)
			t.Logf("%s %s %.6f", k, r.Content, r.Score)
		}
		if got != want {
			t.Fatalf("%s got %s want %s", k, got, want)
		}
		return results[0]
	}
	kw, v := types.KeywordsRetrieverType, types.VectorRetrieverType
	a, b := search(kw, "ab"), search(v, "ca")
	vl, kl := classifyRetrievalResults(ctx, []*types.RetrieveResult{a, b})
	fused := fuseOrDeduplicate(ctx, vl, kl, nil)
	for _, r := range fused {
		t.Logf("hybrid %s %.6f", r.Content, r.Score)
	}
	if len(fused) != 3 || fused[0].ChunkID != id("a") {
		t.Fatal("unexpected RRF")
	}
	p.TagIDs = []string{"b"}
	search(kw, "b")
	search(v, "")
	p.TagIDs = nil
	p.KnowledgeIDs = []string{id("a")}
	search(kw, "a")
	search(v, "a")
	p.KnowledgeIDs = nil
	p.Query = "数据库"
	search(kw, "ba")
	p.Query = "absenttoken"
	search(kw, "")
	p.Query = "向量检索"
	search(kw, "a")
	check(repo.BatchUpdateChunkEnabledStatus(ctx, map[string]bool{id("a"): false}))
	search(kw, "")
	search(v, "c")
	check(repo.DeleteByChunkIDList(ctx, []string{id("c")}, 1024, "manual"))
	search(v, "")
	rows[0].Content = "纯文本关键词"
	check(repo.Save(ctx, rows[0], nil))
	p.Query = "纯文本关键词"
	search(kw, "a")
	search(v, "")
	t.Log("filters, upsert, delete, keyword-only OK")
}
