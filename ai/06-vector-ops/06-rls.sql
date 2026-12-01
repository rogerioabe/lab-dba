-- 06-rls.sql: each tenant sees only its chunks; the worker keeps seeing everything
ALTER TABLE kb.documents ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_by_login ON kb.documents
    FOR SELECT TO tenants
    USING (tenant IN (SELECT kb.my_tenants()));

-- without this policy the worker would see no rows and discard every job as "deleted"
CREATE POLICY worker_all_rows ON kb.documents
    FOR ALL TO embed_worker
    USING (true);
