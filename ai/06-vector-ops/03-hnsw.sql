-- 03-hnsw.sql: the vector index, built without blocking writes (production habit)
SET maintenance_work_mem = '256MB';   -- the HNSW graph is built in memory; too little = much slower build
\timing on
CREATE INDEX CONCURRENTLY documents_embedding_hnsw
    ON kb.documents USING hnsw (embedding vector_cosine_ops);
\timing off
SELECT pg_size_pretty(pg_relation_size('kb.documents_embedding_hnsw')) AS hnsw_size,
       pg_relation_size('kb.documents_embedding_hnsw') / (SELECT count(*) FROM kb.documents) AS bytes_per_chunk;
