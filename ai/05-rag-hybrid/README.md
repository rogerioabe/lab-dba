# 05 — RAG end to end with hybrid search (vector + full-text)

Questions about the PostgreSQL 18 documentation, answered by a local LLM (`llama3.2:3b`)
using only retrieved chunks, with citations.

| Step | File | How |
|---|---|---|
| Ingest | `load.py` | keeps only `<div id="docContent">`, splits by `<h2>/<h3>`, ~800-char chunks, glues each parameter name to its description |
| Embed | `../04-embedding-pipeline` (`worker.py` symlinked) | the lesson 40 trigger + queue + worker, unchanged |
| Keyword index | `01-hybrid.sql` | generated `tsvector` column (`english`) + GIN index |
| Retrieve | `retrieval.py`, `compare.py` | vector, keyword and hybrid (Reciprocal Rank Fusion, k = 60) |
| Generate | `rag.py` | 4 chunks in the prompt, numbered; answer only from context, cite, or "I don't know" |

## How to run

```bash
for page in routine-vacuuming runtime-config-vacuum continuous-archiving \
            warm-standby ddl-rowsecurity auth-pg-hba-conf; do
  curl -sSf -o "docs/$page.html" "https://www.postgresql.org/docs/18/$page.html"
done
psql -X -d aidb -f 01-hybrid.sql
python load.py                      # with ../04-embedding-pipeline/worker.py running
python compare.py "What does autovacuum_vacuum_max_threshold limit?"
python rag.py "What does autovacuum_vacuum_max_threshold limit, and what is its default?"
```

## Results

- Exact identifier (`autovacuum_vacuum_max_threshold`): keyword search found the right chunk first; vector search mixed similar parameters; hybrid put it on top.
- Paraphrase ("who can skip the policies..."): keyword search returned nothing (all words required); vector search found the BYPASSRLS chunk; hybrid followed the vector list.
- Without RAG, the model hallucinated: it described autovacuum_vacuum_threshold instead and gave a default of 20 tuples; with RAG, it answered "100,000,000 tuples" citing the documentation page.
- Out of scope (Oracle Data Guard): <"I don't know based on the documentation" / what it did>.
