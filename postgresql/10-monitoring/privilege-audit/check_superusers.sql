-- check_superusers.sql
-- Lists the logins of ONE cluster that have superuser power, as HTML table rows.
-- Run it once per cluster and append the output to the same file:
--     psql -X -f check_superusers.sql >> superusers_rows.txt
-- Then build one HTML page from all clusters:
--     ./build_html_report.sh "Superuser logins" "Superuser condition" superusers_rows.txt > superusers_report.html
--
-- Conditions reported (logins only):
--   SUPERUSER attribute              the login is a superuser
--   member of superuser role <r>     can SET ROLE <r> and act as superuser
--   member of <pg_*> role            superuser-equivalent predefined role:
--                                    run OS programs or read/write server files
-- Superuser power is cluster-wide, so the database column says "(all databases)".
-- Read-only: only SELECTs. Edit the default logins to skip in the "skip" CTE.

\set QUIET on
\t on
\pset format unaligned
\pset footer off

WITH RECURSIVE skip(rolname) AS (
    VALUES ('postgres')               -- default logins to ignore; add more here
),
cluster AS (
    SELECT COALESCE(NULLIF(current_setting('cluster_name', true), ''), '-')
           || ' @ ' || COALESCE(host(inet_server_addr()), :'HOST')
           || ':' || current_setting('port')
           || ' [id ' || (SELECT system_identifier FROM pg_control_system()) || ']' AS name
),
logins AS (
    SELECT oid, rolname, rolsuper
    FROM pg_roles
    WHERE rolcanlogin
      AND rolname NOT IN (SELECT rolname FROM skip)
),
-- every role each login belongs to, directly or indirectly
chain AS (
    SELECT l.oid AS login_oid, m.roleid AS member_of, 1 AS depth
    FROM logins l
    JOIN pg_auth_members m ON m.member = l.oid
    UNION
    SELECT c.login_oid, m.roleid, c.depth + 1
    FROM chain c
    JOIN pg_auth_members m ON m.member = c.member_of
    WHERE c.depth < 10
),
findings AS (
    SELECT rolname, 'SUPERUSER attribute' AS condition
    FROM logins
    WHERE rolsuper
    UNION
    SELECT l.rolname, 'member of superuser role ' || g.rolname
    FROM chain c
    JOIN logins l ON l.oid = c.login_oid
    JOIN pg_roles g ON g.oid = c.member_of
    WHERE g.rolsuper
    UNION
    SELECT l.rolname, 'member of ' || g.rolname
    FROM chain c
    JOIN logins l ON l.oid = c.login_oid
    JOIN pg_roles g ON g.oid = c.member_of
    WHERE g.rolname IN ('pg_execute_server_program', 'pg_write_server_files', 'pg_read_server_files')
),
report AS (
    SELECT rolname, condition FROM findings
    UNION ALL
    SELECT '-', 'none found'                       -- keeps clean clusters in the report
    WHERE NOT EXISTS (SELECT 1 FROM findings)
)
SELECT format('<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>',
              replace(replace(replace(cl.name,     '&', '&amp;'), '<', '&lt;'), '>', '&gt;'),
              '(all databases)',
              replace(replace(replace(r.rolname,   '&', '&amp;'), '<', '&lt;'), '>', '&gt;'),
              replace(replace(replace(r.condition, '&', '&amp;'), '<', '&lt;'), '>', '&gt;'))
FROM report r
CROSS JOIN cluster cl
ORDER BY r.rolname, r.condition;
