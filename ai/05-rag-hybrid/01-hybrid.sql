-- 01-hybrid.sql: prepare kb.documents for the PostgreSQL documentation and for keyword search
ALTER TABLE kb.documents ADD COLUMN source text;      -- the page each chunk came from

-- Full-text search: a tsvector computed by PostgreSQL itself, kept in sync automatically
ALTER TABLE kb.documents
    ADD COLUMN fts tsvector
    GENERATED ALWAYS AS (to_tsvector('english', title || ' ' || content)) STORED;

CREATE INDEX documents_fts_idx ON kb.documents USING gin (fts);

-- the practice notes from lesson 40 are not documentation
DELETE FROM kb.documents WHERE title LIKE 'Note %';
