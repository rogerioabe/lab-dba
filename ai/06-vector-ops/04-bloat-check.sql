-- 04-bloat-check.sql: live and dead row versions in the table, its TOAST and the HNSW index size
SELECT reltoastrelid::regclass AS toast FROM pg_class WHERE oid = 'kb.documents'::regclass \gset

SELECT 'heap' AS part, pg_size_pretty(table_len) AS size, tuple_count AS live, dead_tuple_count AS dead,
       round(dead_tuple_percent::numeric, 1) AS dead_pct
FROM pgstattuple('kb.documents')
UNION ALL
SELECT 'toast', pg_size_pretty(table_len), tuple_count, dead_tuple_count,
       round(dead_tuple_percent::numeric, 1)
FROM pgstattuple(:'toast')
UNION ALL
SELECT 'hnsw index', pg_size_pretty(pg_relation_size('kb.documents_embedding_hnsw')), NULL, NULL, NULL;
