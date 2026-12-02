# 07 — Phase review: the Secure RAG stack in one command

`phase_check.sh` checks the whole stack built in lessons 37 to 42 and prints PASS/FAIL per item:
services and models on `ai`, pgvector, the embedding queue, the read replica on `ai2` and its slot,
identical `pg_hba.conf` on both nodes, iterative scan, forgotten autovacuum overrides, and the
tenant isolation test of lesson 42. Exit code 0 = healthy.

The access layer of both nodes (firewall + `pg_hba.conf`) is now code:
`ansible/playbooks/ai_access.yml`, with the single source of `pg_hba.conf` in
`ansible/playbooks/files/`.
