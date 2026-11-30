"""compare.py: vector search vs keyword search vs hybrid search, side by side."""
import sys

import psycopg

from retrieval import HYBRID_SQL, KEYWORD_SQL, VECTOR_SQL, search

question = sys.argv[1]

with psycopg.connect("dbname=aidb") as conn:
    print("== vector (meaning)")
    for doc_id, title in search(conn, VECTOR_SQL, question):
        print(f"   {doc_id:>4}  {title}")
    print("== keyword (exact words)")
    for doc_id, title in search(conn, KEYWORD_SQL, question):
        print(f"   {doc_id:>4}  {title}")
    print("== hybrid (RRF)        score  vec  key")
    for doc_id, title, score, vrank, krank in search(conn, HYBRID_SQL, question):
        print(f"   {doc_id:>4}  {title[:40]:<40} {score}  {vrank or '-':>3}  {krank or '-':>3}")
