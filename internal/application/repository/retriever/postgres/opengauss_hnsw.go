package postgres

import (
	"context"
	"fmt"
	"time"

	"github.com/Tencent/WeKnora/internal/logger"
	"gorm.io/gorm"
)

// poc700 rejects CREATE INDEX CONCURRENTLY for HNSW. Serialize builds locally
// and avoid queuing a table lock behind writers. Once acquired, the lock
// allows reads but blocks writes until the transaction commits.
func (g *pgRepository) buildOpenGaussHNSW(dim int) {
	ctx := context.Background()
	log := logger.GetLogger(ctx)
	if dim > maxHNSWHalfvecDimension {
		log.Warnf("[openGauss] HNSW halfvec dimension %d exceeds %d", dim, maxHNSWHalfvecDimension)
		return
	}
	g.ogBuildMu.Lock()
	defer g.ogBuildMu.Unlock()
	if err := g.createOpenGaussHNSW(ctx, dim); err != nil {
		// Keep deduplicating for a cooldown. A later write/search retries even
		// when the other replica rolled back or the table was busy.
		time.AfterFunc(time.Minute, func() { g.hnswSeen.Delete(dim) })
		log.Warnf("[openGauss] HNSW check for dimension %d deferred, retry on use after 1 minute: %v", dim, err)
	}
}

func (g *pgRepository) createOpenGaussHNSW(ctx context.Context, dim int) error {
	return g.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var locked bool
		if err := tx.Raw("SELECT pg_try_advisory_xact_lock(?, ?)", hnswAdvisoryLockKey, dim).Scan(&locked).Error; err != nil {
			return err
		}
		if !locked {
			return fmt.Errorf("another session is checking dimension %d", dim)
		}
		// Match the key, operator class and predicate, independent of the
		// index name. A subset restricted to one KB does not cover this dim.
		covered := func() (bool, error) {
			var ok bool
			err := tx.Raw(`SELECT EXISTS (
				SELECT 1 FROM pg_index i
				JOIN pg_class c ON c.oid = i.indexrelid
				JOIN pg_am am ON am.oid = c.relam
				JOIN pg_opclass op ON op.oid = i.indclass[0]
				WHERE i.indrelid = 'public.embeddings'::regclass
				  AND i.indisvalid AND am.amname = 'hnsw' AND op.opcname = 'halfvec_cosine_ops'
				  AND pg_get_indexdef(i.indexrelid, 1, true) = ?
				  AND (i.indpred IS NULL OR pg_get_expr(i.indpred, i.indrelid) = ?)
			)`, fmt.Sprintf("(embedding::halfvec(%d))", dim), fmt.Sprintf("(dimension = %d)", dim)).Scan(&ok).Error
			return ok, err
		}
		if ok, err := covered(); err != nil || ok {
			return err
		}
		if err := tx.Exec("LOCK TABLE public.embeddings IN SHARE ROW EXCLUSIVE MODE NOWAIT").Error; err != nil {
			return err
		}
		name := hnswIndexName(dim)
		logger.GetLogger(ctx).Infof("[openGauss] Building %s; embeddings writes will wait until commit", name)
		if err := tx.Exec(fmt.Sprintf(
			"CREATE INDEX IF NOT EXISTS %s ON public.embeddings "+
				"USING hnsw ((embedding::halfvec(%d)) halfvec_cosine_ops) "+
				"WITH (m = 16, ef_construction = 64) WHERE dimension = %d", name, dim, dim)).Error; err != nil {
			return err
		}
		if ok, err := covered(); err != nil {
			return err
		} else if !ok {
			return fmt.Errorf("check %s for a conflicting name or invalid definition", name)
		}
		return nil
	})
}
