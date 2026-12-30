# WeKnora on openGauss

Use [opengauss.sql](opengauss.sql) once on a new, empty UTF-8 database in
PG compatibility mode. This schema snapshot is for a single openGauss database
that stores both business data and retrieval indexes. It does not upgrade a
previous installation. Do not run it over an existing database.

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
1024-dimensional embeddings. Add a matching index for other model dimensions.

## Initialize and start

From the repository root, with the target database connection configured,
run the initialization in one transaction.

```sh
gsql -X -v ON_ERROR_STOP=1 -1 -d "$DB_NAME" -p "$DB_PORT" -f migrations/opengauss.sql
```

Use the same database in the WeKnora server configuration. Keep the existing
connection settings and set these environment variables before startup.

```sh
export DB_DRIVER=postgres RETRIEVE_DRIVER=postgres
export WEKNORA_OPENGAUSS=true AUTO_MIGRATE=false
```

The PostgreSQL migration chain assumes PostgreSQL extensions and must stay
disabled for this deployment. Review schema changes manually when upgrading.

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
