package repository

import (
	"context"
	"os"
	"testing"
	"time"

	_ "gitcode.com/opengauss/openGauss-connector-go-pq"
	"github.com/google/uuid"
	"github.com/stretchr/testify/require"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

func openGaussTestTx(t *testing.T) *gorm.DB {
	t.Helper()
	dsn := os.Getenv("WEKNORA_OG_TEST_DSN")
	if dsn == "" {
		t.Skip("requires an initialized disposable openGauss database")
	}
	db, err := gorm.Open(postgres.New(postgres.Config{DriverName: "opengauss", DSN: dsn}), &gorm.Config{})
	require.NoError(t, err)
	pool, err := db.DB()
	require.NoError(t, err)
	t.Cleanup(func() { pool.Close() })
	tx := db.Begin()
	require.NoError(t, tx.Error)
	t.Cleanup(func() { tx.Rollback() })
	return tx
}

func TestOpenGaussTaskClaims(t *testing.T) {
	testKnowledgeClaims(t, openGaussTestTx(t))
}

func TestOpenGaussLinksAndAttachments(t *testing.T) {
	tx := openGaussTestTx(t)
	ctx := context.Background()
	id := uuid.NewString()
	require.NoError(t, tx.Exec("INSERT INTO wiki_pages(id,tenant_id,knowledge_base_id,slug) VALUES (?,1,?,'target')", id, id).Error)
	wiki := NewWikiPageRepository(tx)
	for _, slug := range []string{"first", "first", "文档/2"} {
		require.NoError(t, wiki.AddInLink(ctx, 1, id, "target", slug))
	}
	require.NoError(t, wiki.RemoveInLink(ctx, 2, id, "target", "first"))
	var links string
	read := func() string {
		require.NoError(t, tx.Raw("SELECT in_links::text FROM wiki_pages WHERE id=?", id).Row().Scan(&links))
		return links
	}
	require.JSONEq(t, `["first","文档/2"]`, read())
	require.NoError(t, wiki.RemoveInLink(ctx, 1, id, "target", "first"))
	require.JSONEq(t, `["文档/2"]`, read())

	require.NoError(t, tx.Exec("INSERT INTO sessions(id,tenant_id) VALUES (?,1)", id).Error)
	require.NoError(t, tx.Exec(`INSERT INTO temporary_documents
		(id, tenant_id, session_id, resource_ref, file_name, file_type, file_size, expires_at)
		VALUES (?,1,?,'file','doc.txt','txt',1,'2000-01-01')`, id, id).Error)
	require.NoError(t, tx.Exec(`INSERT INTO messages(session_id,request_id,role,content,attachments)
		VALUES (?,?,'user','sample',?::jsonb)`, id, id, `[{"id":"`+id+`"}]`).Error)
	repo := NewTemporaryDocumentRepository(tx)
	expired := func() bool {
		docs, err := repo.ListExpired(ctx, time.Now(), 100)
		require.NoError(t, err)
		for _, doc := range docs {
			if doc.ID == id {
				return true
			}
		}
		return false
	}
	require.False(t, expired())
	require.NoError(t, tx.Exec("UPDATE sessions SET tenant_id=2 WHERE id=?", id).Error)
	require.True(t, expired())
	require.NoError(t, tx.Exec("UPDATE sessions SET tenant_id=1 WHERE id=?", id).Error)
	require.False(t, expired())
	require.NoError(t, tx.Exec("UPDATE messages SET deleted_at=now() WHERE request_id=?", id).Error)
	require.True(t, expired())
}
