-- 02-sizes.sql: how much space the knowledge base takes, and where
-- 1. storage strategy: 'x' = compressed, may move to TOAST; 'e' = never compressed, moves to TOAST
SELECT attname, attstorage
FROM pg_attribute
WHERE attrelid = 'kb.documents'::regclass AND attname IN ('content', 'embedding');

-- 2. the vectors alone
SELECT count(*) AS chunks,
       round(avg(pg_column_size(embedding))) AS bytes_per_vector,
       pg_size_pretty(sum(pg_column_size(embedding))) AS all_vectors
FROM kb.documents;

-- 3. the table split into its parts
SELECT pg_size_pretty(pg_relation_size(c.oid))          AS heap,
       pg_size_pretty(pg_relation_size(c.reltoastrelid)) AS toast,
       pg_size_pretty(pg_indexes_size(c.oid))           AS indexes,
       pg_size_pretty(pg_total_relation_size(c.oid))    AS total
FROM pg_class c
WHERE c.oid = 'kb.documents'::regclass;
