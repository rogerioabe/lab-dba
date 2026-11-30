"""rag.py: answers a question about PostgreSQL using only the documentation chunks.

1. retrieve: hybrid search finds the best chunks      (retrieval.py)
2. augment:  the chunks go into the prompt, numbered  [1], [2], ...
3. generate: the LLM answers citing the numbers, or says it doesn't know
"""
import sys

import psycopg
import requests

from retrieval import HYBRID_SQL, search

CHAT_URL = "http://localhost:11434/api/chat"
LLM = "llama3.2:3b"
CONTEXT_CHUNKS = 4

SYSTEM = (
    "You answer questions about PostgreSQL using ONLY the numbered context below. "
    "Cite the numbers you used, like [1]. "
    "If the context does not contain the answer, reply exactly: I don't know based on the documentation."
)


def ask(question, use_context=True):
    """Returns (answer, sources, context). With use_context=False the model answers alone (no RAG)."""
    sources, context = [], ""
    # --- R: retrieve the best chunks (hybrid search) ---
    if use_context:
        with psycopg.connect("dbname=aidb") as conn:
            hits = search(conn, HYBRID_SQL, question, top=CONTEXT_CHUNKS)
            for n, (doc_id, title, *_rest) in enumerate(hits, start=1):
                content, source = conn.execute(
                    "SELECT content, source FROM kb.documents WHERE id = %s", [doc_id]
                ).fetchone()
                # --- A (part 1): number each chunk and keep its source ---
                context += f"[{n}] {content}\n\n"
                sources.append(f"[{n}] {title} - {source or 'internal note'}")

    # without RAG, the model receives only the question
    messages = [{"role": "user", "content": question}]

    # --- A (part 2): instructions + context + question ---
    if use_context:
        messages = [
            {"role": "system", "content": SYSTEM + "\n\nContext:\n" + context},
            {"role": "user", "content": question},
        ]

    # --- G: the LLM writes the answer ---
    response = requests.post(
        CHAT_URL,
        json={"model": LLM, "messages": messages, "stream": False, "options": {"temperature": 0}},
        timeout=300,
    )
    response.raise_for_status()
    return response.json()["message"]["content"], sources, context


if __name__ == "__main__":
    question = sys.argv[1]
    no_rag = "--no-rag" in sys.argv
    answer, sources, context = ask(question, use_context=not no_rag)
    if "--show-context" in sys.argv:
        print("----- context sent to the model -----")
        print(context)
        print("-------------------------------------")
    print(answer)
    if sources:
        print("\nSources:")
        for line in sources:
            print("  " + line)
