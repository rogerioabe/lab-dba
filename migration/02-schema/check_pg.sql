-- Post-conversion checks on the PostgreSQL target. Compare with the same queries on Oracle.
SET search_path = helpdesk;

SELECT CASE c.relkind WHEN 'r' THEN 'TABLE' WHEN 'i' THEN 'INDEX' WHEN 'v' THEN 'VIEW' END AS object_type,
       count(*)
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
 WHERE n.nspname = 'helpdesk'
   AND c.relkind IN ('r', 'i', 'v')
 GROUP BY 1;

SELECT contype, count(*)
  FROM pg_constraint
 WHERE connamespace = 'helpdesk'::regnamespace
   AND contype IN ('p', 'u', 'f')
 GROUP BY contype;

SELECT 'tickets' t, count(*) FROM tickets UNION ALL
SELECT 'ticket_comments', count(*) FROM ticket_comments UNION ALL
SELECT 'audit_log', count(*) FROM audit_log UNION ALL
SELECT 'customers', count(*) FROM customers UNION ALL
SELECT 'categories', count(*) FROM categories UNION ALL
SELECT 'agents', count(*) FROM agents UNION ALL
SELECT 'kb_articles', count(*) FROM kb_articles;

SELECT sum(cost) FROM tickets;
SELECT count(*) FROM ticket_comments WHERE body IS NULL;

SELECT table_name, column_name, data_type, numeric_precision, numeric_scale
  FROM information_schema.columns
 WHERE table_schema = 'helpdesk'
   AND table_name = 'tickets'
 ORDER BY ordinal_position;

SELECT opened_at FROM tickets ORDER BY ticket_id LIMIT 3;
