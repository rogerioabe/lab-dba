-- check_privileges.sql
-- For ONE cluster: every login (except superusers and default logins) and a
-- summary of its privileges inside every database, as HTML table rows:
--     cluster | database | username | privileges (summarized per schema)
-- Run it once per cluster and append the output to the same file:
--     psql -X -f check_privileges.sql >> privileges_rows.txt
-- Then build one HTML page with filters:
--     ./build_html_report.sh "Database privileges" "Privileges" privileges_rows.txt > privileges_report.html
--
-- How to read a privilege summary:
--   SELECT all(12)   the privilege on all 12 tables/views of the schema
--   INSERT 3/12      the privilege on 3 of the 12
--   OWNER of 2       owns 2 tables (an owner can do anything on them)
--   schema CREATE    can create objects in the schema
--   future tables    ALTER DEFAULT PRIVILEGES grants for tables created later
-- Privileges include those inherited from other roles and those granted to PUBLIC.
-- CONNECT and TEMP are not listed (PUBLIC has them by default).
-- Requirements: runs in psql (\o \i \connect); the executing user can connect
-- to every database without a password prompt; /tmp is writable (see gen_file).
-- Read-only: only SELECTs.

\set QUIET on
\set ON_ERROR_STOP off
\pset footer off
\set gen_file /tmp/check_privileges_gen.sql
\t on
\pset format unaligned

-- cluster label: cluster_name @ host:port [system identifier]
SELECT COALESCE(NULLIF(current_setting('cluster_name', true), ''), '-')
       || ' @ ' || COALESCE(host(inet_server_addr()), :'HOST')
       || ':' || current_setting('port')
       || ' [id ' || (SELECT system_identifier FROM pg_control_system()) || ']' AS cluster_label
\gset

-- one block per database: \connect + the per-database query
\o :gen_file
SELECT format(E'\\connect %s\n%s', quote_ident(datname), $check$
WITH users AS (
    SELECT oid, rolname
    FROM pg_roles
    WHERE rolcanlogin
      AND NOT rolsuper
      AND rolname NOT IN ('postgres')          -- default logins to ignore; add more here
),
schemas AS (
    SELECT oid, nspname, nspowner
    FROM pg_namespace
    WHERE nspname NOT IN ('pg_catalog', 'information_schema')
      AND nspname NOT LIKE 'pg\_toast%'
      AND nspname NOT LIKE 'pg\_temp%'
),
rels AS (
    SELECT c.oid, c.relowner, s.nspname
    FROM pg_class c
    JOIN schemas s ON s.oid = c.relnamespace
    WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f')
),
-- per user and schema: how many tables have each privilege
tab AS (
    SELECT u.rolname, r.nspname, count(*) AS total,
           count(*) FILTER (WHERE r.relowner = u.oid)                                 AS own,
           count(*) FILTER (WHERE has_any_column_privilege(u.oid, r.oid, 'SELECT'))     AS sel,
           count(*) FILTER (WHERE has_any_column_privilege(u.oid, r.oid, 'INSERT'))     AS ins,
           count(*) FILTER (WHERE has_any_column_privilege(u.oid, r.oid, 'UPDATE'))     AS upd,
           count(*) FILTER (WHERE has_table_privilege(u.oid, r.oid, 'DELETE'))          AS del,
           count(*) FILTER (WHERE has_table_privilege(u.oid, r.oid, 'TRUNCATE'))        AS trn,
           count(*) FILTER (WHERE has_any_column_privilege(u.oid, r.oid, 'REFERENCES')) AS ref,
           count(*) FILTER (WHERE has_table_privilege(u.oid, r.oid, 'TRIGGER'))         AS trg
    FROM users u
    CROSS JOIN rels r
    GROUP BY u.rolname, r.nspname
),
tab_txt AS (
    SELECT rolname, nspname,
           concat_ws(', ',
             CASE WHEN own > 0 THEN 'OWNER of ' || own END,
             CASE WHEN sel = total THEN 'SELECT all(' || total || ')'   WHEN sel > 0 THEN 'SELECT '   || sel || '/' || total END,
             CASE WHEN ins = total THEN 'INSERT all(' || total || ')'   WHEN ins > 0 THEN 'INSERT '   || ins || '/' || total END,
             CASE WHEN upd = total THEN 'UPDATE all(' || total || ')'   WHEN upd > 0 THEN 'UPDATE '   || upd || '/' || total END,
             CASE WHEN del = total THEN 'DELETE all(' || total || ')'   WHEN del > 0 THEN 'DELETE '   || del || '/' || total END,
             CASE WHEN trn = total THEN 'TRUNCATE all(' || total || ')' WHEN trn > 0 THEN 'TRUNCATE ' || trn || '/' || total END,
             CASE WHEN ref = total THEN 'REFERENCES all(' || total || ')' WHEN ref > 0 THEN 'REFERENCES ' || ref || '/' || total END,
             CASE WHEN trg = total THEN 'TRIGGER all(' || total || ')'  WHEN trg > 0 THEN 'TRIGGER '  || trg || '/' || total END
           ) AS txt
    FROM tab
),
-- per user and schema: schema ownership and CREATE
sch_txt AS (
    SELECT u.rolname, s.nspname,
           concat_ws(', ',
             CASE WHEN s.nspowner = u.oid THEN 'schema OWNER' END,
             CASE WHEN s.nspowner <> u.oid AND has_schema_privilege(u.oid, s.oid, 'CREATE') THEN 'schema CREATE' END
           ) AS txt
    FROM users u
    CROSS JOIN schemas s
),
-- default privileges: grants for objects created in the future
def_txt AS (
    SELECT u.rolname, COALESCE(n.nspname, '(all schemas)') AS nspname,
           'future ' || CASE d.defaclobjtype WHEN 'r' THEN 'tables' WHEN 'S' THEN 'sequences'
                                             WHEN 'f' THEN 'functions' WHEN 'T' THEN 'types'
                                             WHEN 'n' THEN 'schemas' ELSE d.defaclobjtype::text END
           || ': ' || string_agg(DISTINCT a.privilege_type, ', ') AS txt
    FROM pg_default_acl d
    LEFT JOIN pg_namespace n ON n.oid = d.defaclnamespace
    CROSS JOIN LATERAL aclexplode(d.defaclacl) a
    JOIN users u ON u.oid = a.grantee
    GROUP BY u.rolname, n.nspname, d.defaclobjtype
),
-- one text per user and schema
per_schema AS (
    SELECT rolname, nspname, string_agg(txt, ', ' ORDER BY ord) AS txt
    FROM (
        SELECT rolname, nspname, txt, 1 AS ord FROM sch_txt WHERE txt <> ''
        UNION ALL
        SELECT rolname, nspname, txt, 2 FROM tab_txt WHERE txt <> ''
        UNION ALL
        SELECT rolname, nspname, txt, 3 FROM def_txt
    ) x
    GROUP BY rolname, nspname
),
-- database-level: owner of the database, CREATE on the database
db_txt AS (
    SELECT u.rolname,
           concat_ws(', ',
             CASE WHEN d.datdba = u.oid THEN 'DATABASE OWNER' END,
             CASE WHEN d.datdba <> u.oid AND has_database_privilege(u.oid, d.oid, 'CREATE') THEN 'database CREATE' END
           ) AS txt
    FROM users u
    CROSS JOIN pg_database d
    WHERE d.datname = current_database()
),
per_user AS (
    SELECT u.rolname,
           concat_ws(' | ',
             NULLIF(dt.txt, ''),
             (SELECT string_agg(p.nspname || ': ' || p.txt, ' | ' ORDER BY p.nspname)
              FROM per_schema p WHERE p.rolname = u.rolname)
           ) AS privileges
    FROM users u
    LEFT JOIN db_txt dt ON dt.rolname = u.rolname
),
report AS (
    SELECT rolname, privileges FROM per_user WHERE privileges <> ''
    UNION ALL
    SELECT '-', 'no privileges for non-superuser logins'   -- keeps empty databases in the report
    WHERE NOT EXISTS (SELECT 1 FROM per_user WHERE privileges <> '')
)
SELECT format('<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>',
              replace(replace(replace(:'cluster_label',     '&', '&amp;'), '<', '&lt;'), '>', '&gt;'),
              replace(replace(replace(current_database(), '&', '&amp;'), '<', '&lt;'), '>', '&gt;'),
              replace(replace(replace(rolname,            '&', '&amp;'), '<', '&lt;'), '>', '&gt;'),
              replace(replace(replace(privileges,         '&', '&amp;'), '<', '&lt;'), '>', '&gt;'))
FROM report
ORDER BY rolname;
$check$)
FROM pg_database
WHERE datallowconn
  AND datname NOT IN ('template0', 'template1')
  AND has_database_privilege(current_user, oid, 'CONNECT')   -- a failed \connect stops a script
ORDER BY datname;
\o

-- databases the executing user cannot connect to are reported, not skipped silently
SELECT format('<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>',
              replace(replace(replace(:'cluster_label', '&', '&amp;'), '<', '&lt;'), '>', '&gt;'),
              replace(replace(replace(datname,          '&', '&amp;'), '<', '&lt;'), '>', '&gt;'),
              '-', 'NOT CHECKED: the executing user cannot connect to this database')
FROM pg_database
WHERE datallowconn
  AND datname NOT IN ('template0', 'template1')
  AND NOT has_database_privilege(current_user, oid, 'CONNECT')
ORDER BY datname;

\i :gen_file
