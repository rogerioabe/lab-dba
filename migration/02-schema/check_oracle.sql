set lines 1000 pages 1000 echo on feedback off
SELECT object_type, COUNT(*)
  FROM dba_objects
 WHERE owner = 'HELPDESK'
   AND object_type IN ('TABLE', 'INDEX', 'VIEW')
 GROUP BY object_type;

SELECT constraint_type, COUNT(*)
  FROM dba_constraints
 WHERE owner = 'HELPDESK'
   AND constraint_type IN ('P', 'U', 'R')
 GROUP BY constraint_type;

SELECT 'tickets' t, COUNT(*) FROM helpdesk.tickets UNION ALL
SELECT 'ticket_comments', COUNT(*) FROM helpdesk.ticket_comments UNION ALL
SELECT 'audit_log', COUNT(*) FROM helpdesk.audit_log UNION ALL
SELECT 'customers', COUNT(*) FROM helpdesk.customers UNION ALL
SELECT 'categories', COUNT(*) FROM helpdesk.categories UNION ALL
SELECT 'agents', COUNT(*) FROM helpdesk.agents UNION ALL
SELECT 'kb_articles', COUNT(*) FROM helpdesk.kb_articles;

SELECT SUM(cost) FROM helpdesk.tickets;
SELECT COUNT(*) FROM helpdesk.ticket_comments WHERE body IS NULL;
