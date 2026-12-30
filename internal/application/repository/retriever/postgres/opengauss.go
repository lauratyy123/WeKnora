package postgres

import (
	"context"
	stdsql "database/sql"
	"fmt"
	"strings"

	_ "gitcode.com/opengauss/openGauss-connector-go-pq"
	"github.com/Tencent/WeKnora/internal/types"
	"github.com/pgvector/pgvector-go"
	pg "gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

func isOpenGauss(db *gorm.DB) bool {
	d, ok := db.Dialector.(*pg.Dialector)
	return ok && d.DriverName == "opengauss"
}
func (g *pgRepository) ogSearch(ctx context.Context, p types.RetrieveParams, vector bool) ([]*types.RetrieveResult, error) {
	kind, match := types.KeywordsRetrieverType, types.MatchTypeKeywords
	if vector {
		kind, match = types.VectorRetrieverType, types.MatchTypeEmbedding
	}
	result := &types.RetrieveResult{RetrieverEngineType: types.PostgresRetrieverEngineType, RetrieverType: kind}
	out := []*types.RetrieveResult{result}
	if p.TopK <= 0 || (!vector && strings.TrimSpace(p.Query) == "") {
		return out, nil
	}
	if p.TopK > 1000 {
		return nil, fmt.Errorf("openGauss TopK exceeds 1000")
	}
	filters := []string{"(is_enabled IS NULL OR is_enabled = true)"}
	var args []any
	add := func(expr string, v any) { filters = append(filters, expr); args = append(args, v) }
	if len(p.KnowledgeBaseIDs) > 0 {
		add("knowledge_base_id IN ?", p.KnowledgeBaseIDs)
	}
	if len(p.KnowledgeIDs) > 0 {
		add("knowledge_id IN ?", p.KnowledgeIDs)
	}
	if len(p.TagIDs) > 0 {
		add("tag_id IN ?", p.TagIDs)
	}
	if len(p.ExcludeKnowledgeIDs) > 0 {
		add("knowledge_id NOT IN ?", p.ExcludeKnowledgeIDs)
	}
	if len(p.ExcludeChunkIDs) > 0 {
		add("chunk_id NOT IN ?", p.ExcludeChunkIDs)
	}
	if len(p.ExcludeGeneratedQuestionKBIDs) > 0 {
		add("NOT (knowledge_base_id IN ? AND "+types.GeneratedQuestionRowPredicate("")+")", p.ExcludeGeneratedQuestionKBIDs)
	}
	const cols = "id,content,source_id,source_type,chunk_id,knowledge_id,knowledge_base_id,tag_id"
	sql := "SELECT " + cols + ", "
	if vector {
		dim := len(p.Embedding)
		if dim == 0 {
			return nil, fmt.Errorf("empty query embedding")
		}
		v := pgvector.NewHalfVector(p.Embedding).String()
		distance := fmt.Sprintf("embedding::halfvec(%d) <=> ?::halfvec(%d)", dim, dim)
		filters = append(filters, liveChunkPredicate, fmt.Sprintf("dimension = %d", dim), "embedding IS NOT NULL")
		sql += "1 - (" + distance + ") AS score FROM embeddings WHERE " + strings.Join(filters, " AND ") + " ORDER BY " + distance + " LIMIT ?"
		args = append(append([]any{v}, args...), v)
	} else {
		add("pg_catalog.bm25_match(content, ?)", p.Query)
		sql += "pg_catalog.bm25_score(content, ?) AS score FROM embeddings WHERE " + strings.Join(filters, " AND ") + " ORDER BY score DESC,id ASC LIMIT ?"
		args = append([]any{p.Query}, args...)
	}
	limit := p.TopK
	var rows []pgVectorWithScore
	run := func(tx *gorm.DB) error {
		if vector {
			if err := tx.Exec("SET LOCAL hnsw_iterative_scan = strict_order").Error; err != nil {
				return err
			}
			if err := tx.Exec(fmt.Sprintf("SET LOCAL hnsw_ef_search = %d", max(100, limit))).Error; err != nil {
				return err
			}
		}
		return tx.Raw(sql, append(args, limit)...).Scan(&rows).Error
	}
	db := g.db.WithContext(ctx)
	var err error
	if vector {
		err = db.Transaction(run)
	} else {
		// The BM25 TopK planner requires a single relation. Check publication
		// in the same snapshot, falling back to the joined query if stale hits
		// could displace a live row. Never return unpublished candidates.
		err = db.Transaction(func(tx *gorm.DB) error {
			if e := run(tx); e != nil || len(rows) == 0 {
				return e
			}
			ids := make([]string, 0, len(rows))
			for _, r := range rows {
				ids = append(ids, r.ChunkID)
			}
			var live []string
			if e := tx.Table("chunks").Where("deleted_at IS NULL AND id IN ?", ids).Pluck("id", &live).Error; e != nil {
				return e
			}
			valid := make(map[string]bool, len(live))
			for _, id := range live {
				valid[id] = true
			}
			for _, r := range rows {
				if !valid[r.ChunkID] {
					rows = nil
					sql = strings.Replace(sql, "FROM embeddings WHERE ", "FROM embeddings WHERE "+liveChunkPredicate+" AND ", 1)
					return run(tx)
				}
			}
			return nil
		}, &stdsql.TxOptions{Isolation: stdsql.LevelRepeatableRead})
	}
	if err != nil {
		return nil, err
	}
	for i := range rows {
		if vector && rows[i].Score < p.Threshold {
			continue
		}
		result.Results = append(result.Results, fromDBVectorEmbeddingWithScore(&rows[i], match))
	}
	return out, nil
}

// A keyword-only row has no vector. Do not serialize it as invalid halfvec '[]'.
func (g *pgRepository) writeRows(ctx context.Context, rows []*pgVector, conflict clause.OnConflict) error {
	db := g.db.WithContext(ctx)
	if !g.openGauss {
		return db.Clauses(conflict).Create(rows).Error
	}
	var plain, vectors []*pgVector
	for _, r := range rows {
		if r.Dimension == 0 {
			plain = append(plain, r)
		} else {
			vectors = append(vectors, r)
		}
	}
	if len(plain) == 0 {
		return db.Clauses(conflict).Create(vectors).Error
	}
	return db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Omit("Embedding").Clauses(conflict).Create(plain).Error; err != nil {
			return err
		}
		if len(vectors) > 0 {
			return tx.Clauses(conflict).Create(vectors).Error
		}
		return nil
	})
}
