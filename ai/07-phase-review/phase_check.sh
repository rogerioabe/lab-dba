#!/usr/bin/env bash
# phase_check.sh: one-command health check of the Secure RAG stack (lessons 37 to 42).
# Run as vagrant on the ai VM. Exit code 0 = everything healthy, 1 = something to look at.

fail=0
check() {   # usage: check "description" expected actual
    if [ "$2" = "$3" ]; then echo "PASS  $1"
    else echo "FAIL  $1 (expected $2, got $3)"; fail=1; fi
}
sql() { psql -X -At -d aidb -c "$1"; }

# 1-2: services on ai
check "postgresql-18 running on ai" active "$(systemctl is-active postgresql-18)"
check "ollama running on ai" active "$(systemctl is-active ollama)"

# 3-4: both models pulled
for model in nomic-embed-text llama3.2:3b; do
    if ollama list | grep -q "^$model"; then check "model $model pulled" yes yes
    else check "model $model pulled" yes no; fi
done

# 5: pgvector in the RAG database
check "pgvector installed in aidb" 1 "$(sql "SELECT count(*) FROM pg_extension WHERE extname = 'vector'")"

# 6-7: the pipeline is up to date (lesson 40)
check "embedding queue empty" 0 "$(sql "SELECT count(*) FROM kb.embedding_queue")"
check "every chunk has an embedding" 0 "$(sql "SELECT count(*) FROM kb.documents WHERE embedding IS NULL")"

# 8-9: the read replica (lesson 42)
check "ai2 streaming" streaming "$(sql "SELECT state FROM pg_stat_replication WHERE application_name = 'ai2'")"
check "slot ai2_replica active" t "$(sql "SELECT active FROM pg_replication_slots WHERE slot_name = 'ai2_replica'")"

# 10: the same access rules on both nodes
local_hba=$(sudo md5sum /var/lib/pgsql/18/data/pg_hba.conf | cut -d' ' -f1)
remote_hba=$(ssh -o BatchMode=yes vagrant@192.168.56.21 'sudo md5sum /var/lib/pgsql/18/data/pg_hba.conf' | cut -d' ' -f1)
check "pg_hba.conf identical on ai and ai2" "$local_hba" "$remote_hba"

# 11: HNSW + RLS returns full results (lesson 42)
check "iterative scan on for aidb" relaxed_order "$(sql "SHOW hnsw.iterative_scan")"

# 12: no autovacuum switched off and forgotten (lesson 42, bloat lab)
check "no autovacuum overrides in schema kb" 0 \
      "$(sql "SELECT count(*) FROM pg_class WHERE relnamespace = 'kb'::regnamespace AND reloptions IS NOT NULL")"

# 13: tenant isolation (lesson 42)
if ~/lab-dba/ai/06-vector-ops/test_rag_isolation.sh >/dev/null 2>&1
then check "tenant isolation test" pass pass
else check "tenant isolation test" pass fail; fi

exit $fail
