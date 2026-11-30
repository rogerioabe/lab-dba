"""retrieval.py: three ways to find the chunks that answer a question."""
from worker import embed, to_vector        # the same embedding model as the pipeline (lesson 40)

TOP = 5

VECTOR_SQL = """
    SELECT id, title
    FROM kb.documents
    WHERE embedding IS NOT NULL
    ORDER BY embedding <=> %(q)s::vector
    LIMIT %(top)s
"""

KEYWORD_SQL = """
    SELECT id, title
    FROM kb.documents, websearch_to_tsquery('english', %(text)s) AS query
    WHERE fts @@ query
    ORDER BY ts_rank_cd(fts, query) DESC
    LIMIT %(top)s
"""

# Reciprocal Rank Fusion: each list votes 1 / (60 + position); the votes are added up.
HYBRID_SQL = """
    WITH semantic AS (
        SELECT id, row_number() OVER (ORDER BY embedding <=> %(q)s::vector) AS rank
        FROM kb.documents
        WHERE embedding IS NOT NULL
        ORDER BY embedding <=> %(q)s::vector
        LIMIT 20
    ),
    keyword AS (
        SELECT id, row_number() OVER (ORDER BY ts_rank_cd(fts, query) DESC) AS rank
        FROM kb.documents, websearch_to_tsquery('english', %(text)s) AS query
        WHERE fts @@ query
        ORDER BY ts_rank_cd(fts, query) DESC
        LIMIT 20
    )
    SELECT d.id, d.title,
           round(coalesce(1.0 / (60 + s.rank), 0) + coalesce(1.0 / (60 + k.rank), 0), 4) AS score,
           s.rank AS vector_rank,
           k.rank AS keyword_rank
    FROM semantic s
    FULL JOIN keyword k USING (id)
    JOIN kb.documents d USING (id)
    ORDER BY score DESC
    LIMIT %(top)s
"""


def search(conn, sql, question, top=TOP):
    params = {"q": to_vector(embed(question)), "text": question, "top": top}
    return conn.execute(sql, params).fetchall()
