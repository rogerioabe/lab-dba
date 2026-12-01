# Runbook — vector workloads (Secure RAG on PostgreSQL)

## Topology

| Component | Where | Connects as |
|---|---|---|
| Primary | `ai` VM (192.168.56.20), port 5432, `/var/lib/pgsql/18/data`, with Ollama | — |
| Read replica | `ai2` VM (192.168.56.21), port 5432, `/var/lib/pgsql/18/data`, unit `postgresql-18` | `replicator` (slot `ai2_replica`) |
| Embedding worker | primary only (writes) | `embed_worker` (`service=embed_worker`) |
| Loader (`load.py`) | primary only (writes) | `vagrant` |
| RAG per tenant (`rag.py`) | replica | `acme_app` / `globex_app` (`service=aidb_acme`, `service=aidb_globex`) |
| Tenant checks on the primary | primary (tests only) | `service=aidb_acme_primary`, `service=aidb_globex_primary` |

Choices on record: asynchronous replication; `hot_standby_feedback = on` (no query cancellations on the
replica, at the cost of delayed cleanup on the primary); `max_slot_wal_keep_size = 1GB`;
`hnsw.iterative_scan = relaxed_order` for the whole `aidb` database.

## Routine checks

```bash
# embedding queue (lesson 40): expect "ok: queue empty"
psql -X -d aidb -x -f ~/lab-dba/ai/04-embedding-pipeline/monitor.sql
# replica streaming and lag
psql -X -c "SELECT application_name, state, replay_lag FROM pg_stat_replication"
ssh vagrant@192.168.56.21 'psql -X -d aidb -Atc "SELECT pg_last_wal_receive_lsn() = pg_last_wal_replay_lsn()"'
# WAL held by the slot (alert above ~500 MB)
psql -X -c "SELECT slot_name, active, wal_status,
            pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)) AS held
            FROM pg_replication_slots"
# who holds the cleanup horizon (alert when xid_age keeps growing)
psql -X -c "SELECT 'slot ' || slot_name AS holder, age(xmin) AS xid_age FROM pg_replication_slots WHERE xmin IS NOT NULL
            UNION ALL
            SELECT 'backend ' || pid, age(backend_xmin) FROM pg_stat_activity WHERE backend_xmin IS NOT NULL
            ORDER BY xid_age DESC"
# bloat and forgotten autovacuum settings
psql -X -d aidb -f ~/lab-dba/ai/06-vector-ops/04-bloat-check.sql
psql -X -d aidb -c "SELECT relname, reloptions FROM pg_class WHERE relnamespace = 'kb'::regnamespace AND reloptions IS NOT NULL"
# tenant isolation (must exit 0)
~/lab-dba/ai/06-vector-ops/test_rag_isolation.sh
```

## Capacity

- One 768-dim `vector` = ~3 KB, stored uncompressed in TOAST (2 TOAST chunks per vector).
- HNSW (m = 16) = ~4 KB per chunk, larger than the vectors themselves.
- Rule: the HNSW index must fit in memory (shared_buffers + OS cache) on the instance that serves searches.
- Projection: `02-sizes.sql`, then total / chunks x expected chunks.
- Levers: more RAM on the replica, `halfvec` (half the size), a model with fewer dimensions.
- Build: `CREATE INDEX CONCURRENTLY` with enough `maintenance_work_mem` (see `03-hnsw.sql`).

## Procedures

### Change the embedding model
1. Add a new column (`embedding_v2 vector(N)`) and build its HNSW index `CONCURRENTLY`.
2. Backfill in batches; `VACUUM kb.documents` between batches.
3. Compare old vs new retrieval on a fixed set of questions; switch the application.
4. Drop the old column and index; reclaim space in a maintenance window (`pg_repack` or `VACUUM FULL`).
Never re-embed everything in place: table, TOAST and HNSW double in size (measured in lesson 42).

### Onboard a new tenant
1. `CREATE ROLE <tenant>_app LOGIN IN ROLE tenants;` then `\password <tenant>_app`.
2. `INSERT INTO kb.tenant_members VALUES ('<tenant>_app', '<tenant>');`
3. Map its pages in `TENANT_OF_PAGE` (`load.py`) and load.
4. No `pg_hba.conf` change: `+tenants` already covers members.
5. Run `test_rag_isolation.sh`.

### Change an access rule
`pg_hba.conf` is not replicated and must be IDENTICAL on ai and ai2, written in terms of who the
clients are (agent host, `samehost`), never "who I am". Apply the same edit on both, reload both, then
compare `sudo md5sum /var/lib/pgsql/18/data/pg_hba.conf` on both nodes: the hashes must match.

### Rebuild the replica
1. On ai2: `sudo systemctl stop postgresql-18`.
2. On ai: `psql -X -c "SELECT pg_drop_replication_slot('ai2_replica')"` (if it still exists).
3. On ai2: move `/var/lib/pgsql/18/data` away and recreate it empty (owner postgres, mode 0700),
   then repeat lesson 42, steps 15 to 18.
4. Re-apply the replica-only settings in `postgresql.auto.conf` (step 16). `pg_hba.conf` comes from
   the primary's copy and is already identical (check with `md5sum`).

## Known incidents

| Symptom | Likely cause | First action |
|---|---|---|
| Answers outdated, queue empty, worker logs "no longer exists, job removed" | worker lost its RLS policy | `test_rag_isolation.sh` (test 8); restore `worker_all_rows` |
| A tenant gets "I don't know" for documents it owns | HNSW + RLS post-filtering | `SHOW hnsw.iterative_scan` in a tenant session; must be `relaxed_order` |
| Access rules differ between primary and replica (isolation tests 9-10 fail) | `pg_hba.conf` changed on one instance only | compare `md5sum` on both nodes; make the files identical; reload |
| Primary disk filling with WAL | ai2 down, slot holding WAL | check the slot query; bring ai2 back or drop the slot |
| VACUUM reports "N are dead but not yet removable"; tables keep growing | ai2 down: the slot keeps its old `xmin` (hot_standby_feedback); or an old `idle in transaction` session | horizon query; bring ai2 back (or drop the slot); end the old session |
| "canceling statement due to conflict with recovery" on the replica | `hot_standby_feedback` off | turn it on in ai2's `postgresql.auto.conf`, reload |
| Table and index twice the expected size | re-embedding in place | `04-bloat-check.sql`; plan `pg_repack` |
