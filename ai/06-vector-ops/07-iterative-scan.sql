-- 07-iterative-scan.sql: HNSW + RLS, without and with iterative scan
-- usage: psql "service=..." -v q="<vector>" -f 07-iterative-scan.sql
SET enable_seqscan = off;   -- force the HNSW index (with ~380 rows the planner would read the whole table)
SET hnsw.iterative_scan = off;
SELECT count(*) AS results_without_iterative_scan
FROM (SELECT id FROM kb.documents ORDER BY embedding <=> :'q' LIMIT 4) AS top;
SET hnsw.iterative_scan = relaxed_order;
SELECT count(*) AS results_with_iterative_scan
FROM (SELECT id FROM kb.documents ORDER BY embedding <=> :'q' LIMIT 4) AS top;
