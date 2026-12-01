# 06 — Operating vector workloads + RLS for the RAG agent

Takes the RAG of lesson 41 towards production: a read replica for searches, sizing,
embedding bloat, and tenant isolation enforced by the database (not by the prompt).

| Step | File | What it shows |
|---|---|---|
| Read replica | `ansible/playbooks/ai_replica.yml`, `01-replicator.sql`, `pg_basebackup -R -C -S` | VM `ai2` (packages by Ansible, data by streaming), TLS certificate with SAN for both hosts, slot capped by `max_slot_wal_keep_size` |
| Sizing | `02-sizes.sql`, `03-hnsw.sql` | ~3 KB per 768-dim vector (TOAST, uncompressed); HNSW ~4 KB per chunk |
| Bloat | `04-bloat-check.sql` | a full re-embedding doubles table, TOAST and HNSW; VACUUM frees space but does not shrink files |
| Tenants | `05-tenants.sql`, `06-rls.sql` | RLS by login (lesson 15 design) on `kb.documents`; explicit policy for the worker |
| Iterative scan | `07-iterative-scan.sql` | HNSW + RLS returned 0 of 4 results for a tenant; `hnsw.iterative_scan = relaxed_order` returns 4 |
| Isolation test | `test_rag_isolation.sh` | 10 checks on primary and replica: reads, HNSW search with iterative scan, worker visibility, TLS-only access |
| Runbook | `runbook.md` | topology, routine checks, capacity, procedures, known incidents |

## Results

- Re-embedding all vectors in place: heap 744k -> 752k, TOAST 1016k -> 2032k, HNSW 1024k -> 2040k.
- HNSW search as globex for a vacuum question: 0 results without iterative scan, 4 with `relaxed_order`.
- `pg_hba.conf` is not replicated: the tenant login was refused on ai2 ("no pg_hba.conf entry") until the same rules were applied there; both files are kept identical (same `md5sum`).
- Isolation test: 10 PASS; with the worker policy broken, test 8 fails (worker sees 0 rows).
