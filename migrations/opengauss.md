# WeKnora on openGauss

Use a dedicated UTF-8 database in PG compatibility mode with `public` as
the current schema. One database stores both business data and retrieval
indexes. The baseline is for new deployments. It does not migrate existing
PostgreSQL data. For existing openGauss databases see the upgrade notes below.

## Requirements

Tested with the [poc700 ARM64 server package for openEuler 24.03, 20261226](https://download-opengauss.osinfra.cn/archive_test/custemer_service/poc700/20261226/openGauss-Server-7.0.0-openEuler24.03-aarch64.tar.bz2)
at commit `ce258950`. Packages built from the same commit can ship different
extensions. Check the target database before deployment.

```sql
SHOW sql_compatibility;
SHOW server_encoding;
SELECT name, default_version FROM pg_available_extensions
WHERE name IN ('uuid-ossp', 'pg_trgm');
```

The tested package includes uuid-ossp 1.1 and pg_trgm 1.6. Use a database
owner with permission to create these extensions, or have an administrator
install them in the public schema first. The schema uses UUID v4 defaults,
trigram GIN indexes for Wiki titles, captions and OCR text, and
`jsonb_path_ops` for Wiki source references and message attachments.

BM25 and halfvec/HNSW come from the database kernel. The script does not
install pg_search or vector. The included HNSW expression index targets
1024-dimensional embeddings.

## Automatic HNSW indexes

With automatic migrations enabled, the first single write, batch write or
vector search for a dimension schedules a background index check. The app
reuses a valid matching cosine index, including the initial 1024-dimensional
index. Models of the same dimension share an index. The tested openGauss
build supports halfvec HNSW up to 4000 dimensions.

**Writes to embeddings wait during index construction.** This build rejects
`CREATE INDEX CONCURRENTLY` for HNSW. The worker uses a transaction advisory
lock per dimension and a NOWAIT table lock. Reads can continue. When a lock
is busy or creation fails, a later request can retry after one minute.
Check logs for errors. An invalid or conflicting index is never dropped
automatically. Inspect it before repairing it manually.

For large tables, set `WEKNORA_OPENGAUSS_AUTO_HNSW=false` on every replica
before changing models and build the index during a maintenance window.
`AUTO_MIGRATE=false` also disables automatic index creation. Neither switch
removes existing indexes. Example for 1536 dimensions:

```sql
CREATE INDEX embeddings_embedding_idx_1536 ON public.embeddings
USING hnsw ((embedding::halfvec(1536)) halfvec_cosine_ops)
WITH (m=16, ef_construction=64) WHERE dimension=1536;
```

To run the index integration test, set `WEKNORA_OG_HNSW_DSN` to a fresh,
disposable database initialized with this baseline and run
`go test ./internal/application/repository/retriever/postgres -run TestOpenGaussAutoHNSW -count=1`.
The test creates indexes and writes sample data.

## Initialize and start

Keep the existing connection settings and set these variables before startup.

```sh
export DB_DRIVER=postgres RETRIEVE_DRIVER=postgres
export WEKNORA_OPENGAUSS=true
```

Choose one initialization method.

* **Automatic** (default, `AUTO_MIGRATE=true`). Start the server against an
  empty database. A transaction-scoped advisory lock serializes concurrent
  startups. The embedded [baseline](opengauss.sql) and version 2 marker in
  `public.weknora_og_schema` commit together. Subsequent starts check the
  marker and core objects without replaying the baseline. An unknown version
  or existing public tables without the marker stop automatic initialization.
* **External** (`AUTO_MIGRATE=false`). For a database initialized manually
  with this baseline, keep this setting on every replica. The server checks
  core objects and extensions without running DDL. For a new database, a DBA
  can apply the baseline once using the command below. Never replay it on
  an existing database.

```sh
gsql -X -v ON_ERROR_STOP=1 -1 -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -f migrations/opengauss.sql
```

## Upgrading the image metadata triggers (v1 to v2)

The previous baseline omitted the JSON parser called by the image triggers.
Back up the database before upgrading. Do not replay the full baseline.

* With automatic migrations, a v1 database with a WeKnora version marker
  gets the helper and the v2 marker in one transaction. Older binaries
  reject v2 on automatic startup. Upgrade all replicas together and plan
  for this restriction before rolling back the application.
* With external schema management, apply only the following script as the
  schema owner before deploying the new binary. Leave `AUTO_MIGRATE=false`.
  The script is repeatable and does not change version markers.

```sh
gsql -X -v ON_ERROR_STOP=1 -1 -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -f migrations/opengauss/000002_chunk_images.up.sql
```

Both modes require the parser, the image table and all three enabled
sync triggers at startup. If a trigger is missing, compare the trigger
definitions in `opengauss.sql` with your deployment before repairing it.
Retry failed file imports separately. The upgrade does not reparse files
or backfill old image metadata.

Both modes bypass the PostgreSQL migration chain. Review future upstream
schema changes separately. Startup checks do not validate every column or
grant. Use the external mode for least-privilege runtime accounts.

## Docker Compose with an external database

Use Compose 2.24.4 or later. Configure the normal application secrets in
`.env`, plus DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD, DB_SSLMODE and
AUTO_MIGRATE. Use a host reachable from the application container. Build the
app from this checkout. The overlay excludes the bundled PostgreSQL service
and retains Redis and docreader. Do not combine it with the Langfuse profile.

```sh
docker compose -f docker-compose.yml -f docker-compose.opengauss.yml up -d --build
```

## Verify

```sql
SELECT uuid_generate_v4(), similarity('WeKnora', 'WeKnora');
SELECT indexname, indexdef FROM pg_indexes
WHERE schemaname = 'public' AND indexname IN (
    'idx_wiki_pages_title_trgm', 'idx_chunk_images_caption_trgm',
    'idx_chunk_images_ocr_trgm', 'idx_wiki_pages_source_refs',
    'idx_messages_live_attachments', 'embeddings_content_bm25',
    'embeddings_hnsw_1024'
) ORDER BY indexname;
```

Expect a UUID, similarity 1 and seven index definitions. Use
`EXPLAIN ANALYZE` on representative queries to check index selection after
loading data. The optimizer may select a sequential scan on small tables.

## Regression tests

Use two separate disposable databases. Set `WEKNORA_OG_EMPTY_DSN` to a
fresh empty database for the concurrent bootstrap test and
`WEKNORA_OG_TEST_DSN` to an initialized test database for repository and
retrieval tests. The bootstrap test leaves its schema in place. Do not use
production credentials or data.

```sh
go test -count=1 ./internal/database ./internal/container ./internal/application/repository ./internal/application/repository/retriever/postgres
go test -count=1 internal/application/service/knowledgebase_search_fusion.go internal/application/service/opengauss_integration_test.go
```
