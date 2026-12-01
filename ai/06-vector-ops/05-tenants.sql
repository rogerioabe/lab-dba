-- 05-tenants.sql: every chunk belongs to a customer (tenant), and each login maps to its tenant
ALTER TABLE kb.documents ADD COLUMN tenant text;

-- the six pages are split between two customers
UPDATE kb.documents SET tenant = 'acme'
WHERE source LIKE '%/routine-vacuuming.html' OR source LIKE '%/runtime-config-vacuum.html'
   OR source LIKE '%/continuous-archiving.html' OR source IS NULL;
UPDATE kb.documents SET tenant = 'globex'
WHERE source LIKE '%/warm-standby.html' OR source LIKE '%/ddl-rowsecurity.html'
   OR source LIKE '%/auth-pg-hba-conf.html';

ALTER TABLE kb.documents ALTER COLUMN tenant SET NOT NULL;

-- the map "login -> tenant", readable only by its owner
CREATE ROLE kb_owner NOLOGIN;
CREATE TABLE kb.tenant_members (
    role_name name NOT NULL PRIMARY KEY,
    tenant    text NOT NULL
);
INSERT INTO kb.tenant_members VALUES ('acme_app', 'acme'), ('globex_app', 'globex');
GRANT USAGE ON SCHEMA kb TO kb_owner;
GRANT SELECT ON kb.tenant_members TO kb_owner;

-- the tenant of whoever logged in (same design as lesson 15)
CREATE FUNCTION kb.my_tenants() RETURNS SETOF text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path = pg_catalog, kb
AS $$
    SELECT tenant FROM kb.tenant_members WHERE role_name = session_user
$$;
ALTER FUNCTION kb.my_tenants() OWNER TO kb_owner;
REVOKE EXECUTE ON FUNCTION kb.my_tenants() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION kb.my_tenants() TO tenants;

-- the tenant logins from lesson 15 may now read the knowledge base
GRANT CONNECT ON DATABASE aidb TO tenants;
GRANT USAGE ON SCHEMA kb TO tenants;
GRANT SELECT ON kb.documents TO tenants;
