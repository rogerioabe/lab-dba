#!/usr/bin/env bash
# test_rag_isolation.sh: proves that each tenant's RAG reads only its own chunks,
# on the replica (ai2) and on the primary (ai), and that the worker still sees everything.
# Run as vagrant (superuser through the local socket) on the ai VM.
# Exit code 0 = isolation holds, 1 = something failed.

fail=0
check() {   # usage: check "description" expected actual
    if [ "$2" = "$3" ]; then echo "PASS  $1"
    else echo "FAIL  $1 (expected $2, got $3)"; fail=1; fi
}

# Tests 1-4: plain reads, on both instances
# (services without suffix = replica ai2; "_primary" = primary ai)
for suffix in "" _primary; do
    n=$(psql -X -At "service=aidb_acme$suffix" -c "SELECT count(*) FROM kb.documents WHERE tenant <> 'acme'")
    check "aidb_acme$suffix: acme sees no globex rows" 0 "$n"
    n=$(psql -X -At "service=aidb_globex$suffix" -c "SELECT count(*) FROM kb.documents WHERE tenant <> 'globex'")
    check "aidb_globex$suffix: globex sees no acme rows" 0 "$n"
done

# Test 5: vector search through the HNSW index, as acme, with a question vector taken
# from the middle of globex data: no foreign rows, and still the 4 results asked for
q=$(psql -X -At -d aidb -c "SELECT embedding FROM kb.documents WHERE tenant = 'globex' ORDER BY id LIMIT 1")
# the SQL goes through stdin (printf), because psql does not expand :'q' inside -c
r=$(printf '%s\n' \
      "SET enable_seqscan = off;" \
      "SELECT count(*) || '|' || count(*) FILTER (WHERE tenant <> 'acme')
       FROM (SELECT tenant FROM kb.documents ORDER BY embedding <=> :'q' LIMIT 4) AS top;" \
    | psql -X -At -q "service=aidb_acme" -v q="$q")
check "vector search as acme: 4 results, 0 foreign (results|foreign)" "4|0" "$r"

# Tests 6-7: the tenant map and the queue are off limits for tenants
if psql -X -q "service=aidb_acme" -c "SELECT 1 FROM kb.tenant_members LIMIT 1" >/dev/null 2>&1
then check "acme cannot read the tenant map" denied allowed
else check "acme cannot read the tenant map" denied denied; fi
if psql -X -q "service=aidb_acme" -c "SELECT 1 FROM kb.embedding_queue LIMIT 1" >/dev/null 2>&1
then check "acme cannot read the embedding queue" denied allowed
else check "acme cannot read the embedding queue" denied denied; fi

# Test 8: the worker must keep seeing every row, or it discards jobs as "deleted"
total=$(psql -X -At -d aidb -c "SELECT count(*) FROM kb.documents")
seen=$(psql -X -At "service=embed_worker" -c "SELECT count(*) FROM kb.documents")
check "embed_worker sees all rows" "$total" "$seen"

# Tests 9-10: a tenant without TLS is refused on both instances (pg_hba.conf is not replicated)
for suffix in "" _primary; do
    if psql -X -q "service=aidb_acme$suffix sslmode=disable" -c "SELECT 1" >/dev/null 2>&1
    then check "aidb_acme$suffix: tenant without TLS refused" refused accepted
    else check "aidb_acme$suffix: tenant without TLS refused" refused refused; fi
done

exit $fail
