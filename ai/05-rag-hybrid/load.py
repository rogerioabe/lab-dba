"""load.py: turns PostgreSQL documentation pages into chunks in kb.documents.

For each HTML file in docs/: keep only the documentation text (inside <div id="docContent">),
split it by section (<h2>/<h3>), pack paragraphs into chunks of about 800 characters
and insert them. The trigger from lesson 40 queues each chunk; the worker embeds it.

Usage:  python load.py --dry-run     (show the chunks, change nothing)
        python load.py               (replace the chunks of each page in the database)
"""
import sys
from html.parser import HTMLParser
from pathlib import Path

import psycopg

BASE_URL = "https://www.postgresql.org/docs/18/"
CHUNK_SIZE = 800                       # characters, roughly 150-200 words

TENANT_OF_PAGE = {                     # lesson 42: every chunk belongs to a customer
    "routine-vacuuming.html": "acme",
    "runtime-config-vacuum.html": "acme",
    "continuous-archiving.html": "acme",
    "warm-standby.html": "globex",
    "ddl-rowsecurity.html": "globex",
    "auth-pg-hba-conf.html": "globex",
}

class DocParser(HTMLParser):
    """Collects (section title, paragraph text) pairs from one documentation page."""

    TEXT_TAGS = {"p", "li", "dt"}     # the elements whose text we keep

    def __init__(self):
        super().__init__()
        self.depth = 0                 # how deep we are inside <div id="docContent">
        self.section = ""              # the current <h2>/<h3> title
        self.heading = None            # text of a heading being read
        self.buffer = None             # text of a paragraph being read
        self.term = ""                 # a <dt> (parameter name) waiting for its description
        self.paragraphs = []           # result: list of (section, text)

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if self.depth == 0:
            if tag == "div" and attrs.get("id") == "docContent":
                self.depth = 1
            return
        if tag == "div":
            self.depth += 1
        elif tag in ("h2", "h3"):
            self.heading = ""
        elif tag in self.TEXT_TAGS and self.buffer is None:
            self.buffer = ""

    def handle_endtag(self, tag):
        if self.depth == 0:
            return
        if tag == "div":
            self.depth -= 1
        elif tag in ("h2", "h3") and self.heading is not None:
            self.section = " ".join(self.heading.replace("#", "").split())
            self.heading = None
        elif tag in self.TEXT_TAGS and self.buffer is not None:
            text = " ".join(self.buffer.split())
            self.buffer = None
            if tag == "dt":            # keep the parameter name to glue it to its description
                self.term = text.replace("#", "").strip()
            elif text:
                if self.term:
                    text = f"{self.term}: {text}"
                    self.term = ""
                self.paragraphs.append((self.section, text))

    def handle_data(self, data):
        if self.heading is not None:
            self.heading += data
        elif self.buffer is not None:
            self.buffer += data


def chunks_of(paragraphs):
    """Pack consecutive paragraphs of the same section into chunks of ~CHUNK_SIZE characters."""
    chunks, section, current = [], None, ""
    for sec, text in paragraphs:
        if sec != section or len(current) + len(text) > CHUNK_SIZE:
            if current:
                chunks.append((section, current))
            section, current = sec, text
        else:
            current = f"{current} {text}"
    if current:
        chunks.append((section, current))
    return chunks


def main():
    dry_run = "--dry-run" in sys.argv
    files = sorted(Path("docs").glob("*.html"))
    with psycopg.connect("dbname=aidb") as conn:
        for path in files:
            parser = DocParser()
            parser.feed(path.read_text(encoding="utf-8"))
            chunks = chunks_of(parser.paragraphs)
            url = BASE_URL + path.name
            print(f"{path.name}: {len(parser.paragraphs)} paragraphs -> {len(chunks)} chunks")
            if dry_run:
                for section, text in chunks[:2]:
                    print(f"   [{section}] {text[:120]}...")
                continue
            conn.execute("DELETE FROM kb.documents WHERE source = %s", [url])
            for n, (section, text) in enumerate(chunks, start=1):
                conn.execute(
                    "INSERT INTO kb.documents (title, content, source, tenant) VALUES (%s, %s, %s, %s)",
                    [f"{section} (part {n})", f"{section}\n{text}", url, TENANT_OF_PAGE[path.name]],
                )
    if not dry_run:
        print("done: the worker will embed the new chunks")


if __name__ == "__main__":
    main()
