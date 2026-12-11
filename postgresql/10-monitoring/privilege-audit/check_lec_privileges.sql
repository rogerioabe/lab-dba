-- check_lec_privileges.sql
-- Finds roles named *_lec (meant to be read-only) that can do more than read.
-- Output is summarized per role and schema, not per table.
-- Runs as ONE script (psql -X -f check_lec_privileges.sql):
--   part 1 runs once (cluster-wide catalogs: roles, memberships, databases);
--   part 2 discovers every database, writes a temporary psql script that
--   \connects to each one and runs the per-database checks, then runs it.
-- Requirements: the script runs in psql (meta-commands \o \i \connect);
-- the executing user can connect to every database (superuser or a monitoring
-- role) without a password prompt (peer, .pgpass or PGPASSWORD);
-- the client host can write the temporary file below.
-- Read-only: it only runs SELECTs.

\set ON_ERROR_STOP off
\set QUIET on
\pset footer off
\pset null '-'
\set gen_file /tmp/check_lec_gen.sql

\echo '#################################################################'
\echo '# Part 1 - cluster-wide (role attributes, memberships, databases)'
\echo '# Superusers are reported by check_superusers.sql'
\echo '#################################################################'

\echo
\echo '== 1.1 *_lec roles with elevated attributes (expected: none)'
\echo '   (SUPERUSER is covered by check_superusers.sql)'
SELECT rolname, rolcanlogin AS login,
       rolcreaterole AS createrole, rolcreatedb AS createdb,
       rolbypassrls AS bypassrls, rolreplication AS replication
FROM pg_roles
WHERE rolname LIKE '%\_lec'
  AND (rolcreaterole OR rolcreatedb OR rolbypassrls OR rolreplication)
ORDER BY rolname;

\echo
\echo '== 1.2 *_lec roles and every role they belong to, directly or indirectly =='
\echo '   (watch for pg_write_all_data, pg_write_server_files, pg_execute_server_program,'
\echo '    pg_signal_backend, and any application role with write grants)'
WITH RECURSIVE chain AS (
    SELECT r.oid AS lec_oid, m.roleid AS member_of, 1 AS depth
    FROM pg_roles r
    JOIN pg_auth_members m ON m.member = r.oid
    WHERE r.rolname LIKE '%\_lec'
    UNION
    SELECT c.lec_oid, m.roleid, c.depth + 1
    FROM chain c
    JOIN pg_auth_members m ON m.member = c.member_of
    WHERE c.depth < 10
)
SELECT l.rolname AS lec_role, g.rolname AS member_of, min(c.depth) AS depth,
       g.rolname IN ('pg_write_all_data', 'pg_write_server_files',
                     'pg_execute_server_program', 'pg_signal_backend')
       OR g.rolsuper AS red_flag
FROM chain c
JOIN pg_roles l ON l.oid = c.lec_oid
JOIN pg_roles g ON g.oid = c.member_of
GROUP BY l.rolname, g.rolname, g.rolsuper
ORDER BY red_flag DESC, lec_role, depth, member_of;

\echo
\echo '== 1.3 Databases per *_lec role (CONNECT comes from PUBLIC by default)'
SELECT r.rolname AS lec_role,
       string_agg(d.datname, ', ' ORDER BY d.datname)
         FILTER (WHERE has_database_privilege(r.oid, d.oid, 'CONNECT')) AS can_connect_to,
       string_agg(d.datname, ', ' ORDER BY d.datname)
         FILTER (WHERE d.datdba = r.oid OR has_database_privilege(r.oid, d.oid, 'CREATE')) AS owns_or_can_create_in
FROM pg_roles r
CROSS JOIN pg_database d
WHERE r.rolname LIKE '%\_lec'
  AND NOT r.rolsuper
  AND d.datallowconn
  AND d.datname NOT IN ('template0', 'template1')
GROUP BY r.rolname
ORDER BY lec_role;

\echo
\echo '#################################################################'
\echo '# Part 2 - inside every database'
\echo '#################################################################'

-- Build a temporary psql script: for each database, \connect + the checks.
-- Edit the NOT IN list to skip more databases (for example, 'postgres').
\t on
\pset format unaligned
\o :gen_file
SELECT format(E'\\connect %s\n\\echo\n\\echo ''================ database: %s ================''\n%s',
              quote_ident(datname), replace(datname, '''', ''''''), $check$
\echo '-- 2.1 Write privileges per *_lec role and schema (one line per schema)'
\echo '--     all_tables = t means every table in the schema: the signature of GRANT ... ON ALL TABLES'
WITH objs AS (
    SELECT r.rolname, n.nspname, c.oid, c.relowner = r.oid AS owner,
           has_any_column_privilege(r.oid, c.oid, 'INSERT')     AS ins,
           has_any_column_privilege(r.oid, c.oid, 'UPDATE')     AS upd,
           has_table_privilege(r.oid, c.oid, 'DELETE')          AS del,
           has_table_privilege(r.oid, c.oid, 'TRUNCATE')        AS trn,
           has_table_privilege(r.oid, c.oid, 'TRIGGER')         AS trg,
           has_any_column_privilege(r.oid, c.oid, 'REFERENCES') AS ref
    FROM pg_roles r
    CROSS JOIN pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE r.rolname LIKE '%\_lec'
      AND NOT r.rolsuper
      AND c.relkind IN ('r', 'p', 'v', 'm', 'f')
      AND n.nspname NOT IN ('pg_catalog', 'information_schema')
      AND n.nspname NOT LIKE 'pg\_toast%'
      AND n.nspname NOT LIKE 'pg\_temp%'
)
SELECT rolname AS lec_role, nspname AS schema,
       count(*) AS tables_in_schema,
       count(*) FILTER (WHERE owner OR ins OR upd OR del OR trn OR trg OR ref) AS writable,
       count(*) FILTER (WHERE owner OR ins OR upd OR del OR trn OR trg OR ref) = count(*) AS all_tables,
       count(*) FILTER (WHERE owner) AS owned,
       concat_ws(', ',
         CASE WHEN bool_or(ins) THEN 'INSERT' END, CASE WHEN bool_or(upd) THEN 'UPDATE' END,
         CASE WHEN bool_or(del) THEN 'DELETE' END, CASE WHEN bool_or(trn) THEN 'TRUNCATE' END,
         CASE WHEN bool_or(trg) THEN 'TRIGGER' END, CASE WHEN bool_or(ref) THEN 'REFERENCES' END
       ) AS privileges_seen
FROM objs
GROUP BY rolname, nspname
HAVING count(*) FILTER (WHERE owner OR ins OR upd OR del OR trn OR trg OR ref) > 0
ORDER BY all_tables DESC, lec_role, schema;

\echo '-- 2.2 Schemas a *_lec role owns or can CREATE objects in'
\echo '--     (before PG15, PUBLIC has CREATE on schema public by default)'
SELECT r.rolname AS lec_role, n.nspname AS schema,
       n.nspowner = r.oid AS owner,
       has_schema_privilege(r.oid, n.oid, 'CREATE') AS can_create
FROM pg_roles r
CROSS JOIN pg_namespace n
WHERE r.rolname LIKE '%\_lec'
  AND NOT r.rolsuper
  AND n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND n.nspname NOT LIKE 'pg\_toast%'
  AND n.nspname NOT LIKE 'pg\_temp%'
  AND (n.nspowner = r.oid OR has_schema_privilege(r.oid, n.oid, 'CREATE'))
ORDER BY lec_role, schema;

\echo '-- 2.3 Default privileges that will give a *_lec role write access to FUTURE objects'
SELECT pg_get_userbyid(d.defaclrole) AS when_created_by,
       COALESCE(n.nspname, '(all schemas)') AS schema,
       CASE d.defaclobjtype WHEN 'r' THEN 'tables' WHEN 'S' THEN 'sequences'
                            WHEN 'f' THEN 'functions' WHEN 'T' THEN 'types'
                            WHEN 'n' THEN 'schemas' ELSE d.defaclobjtype::text END AS objects,
       g.rolname AS lec_role,
       string_agg(a.privilege_type, ', ' ORDER BY a.privilege_type) AS privileges
FROM pg_default_acl d
LEFT JOIN pg_namespace n ON n.oid = d.defaclnamespace
CROSS JOIN LATERAL aclexplode(d.defaclacl) a
JOIN pg_roles g ON g.oid = a.grantee
WHERE g.rolname LIKE '%\_lec'
  AND a.privilege_type NOT IN ('SELECT', 'USAGE', 'EXECUTE')
GROUP BY 1, 2, 3, 4
ORDER BY lec_role, schema;
$check$)
FROM pg_database
WHERE datallowconn
  AND datname NOT IN ('template0', 'template1')
  AND has_database_privilege(current_user, oid, 'CONNECT')  -- a failed \connect stops a script
ORDER BY datname;
\o
\t off
\pset format aligned
\echo
\echo '== Databases skipped because the executing user cannot CONNECT (check them by hand) =='
SELECT datname FROM pg_database
WHERE datallowconn AND datname NOT IN ('template0', 'template1')
  AND NOT has_database_privilege(current_user, oid, 'CONNECT')
ORDER BY datname;

\i :gen_file

\echo
\echo '== done. Temporary file left at:' :gen_file
