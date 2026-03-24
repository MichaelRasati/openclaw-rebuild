import os
import re
import json
import time
import sqlite3
from pathlib import Path
import fitz  # PyMuPDF

DOCS_ROOT = Path(os.environ.get("DOCS_ROOT", str(Path.home() / ".openclaw/workspace-docs/docs")))
DB_PATH = Path(os.environ.get("DOCS_INDEX_DB", str(Path.home() / ".openclaw/workspace-docs/docsvc/index.sqlite")))

def find_internal_urls_file() -> Path | None:
    # Accept many names: Internal_URLs, Internal_URLs.json, .json5, .csv, .txt
    candidates = [
        DOCS_ROOT / "Internal_URLs",
        DOCS_ROOT / "Internal_URLs.json",
        DOCS_ROOT / "Internal_URLs.json5",
        DOCS_ROOT / "Internal_URLs.csv",
        DOCS_ROOT / "Internal_URLs.txt",
        DOCS_ROOT / "internal_urls.json",
        DOCS_ROOT / "internal_urls.csv",
    ]
    for p in candidates:
        if p.exists():
            return p
    # fallback: any file starting with Internal_URLs*
    for p in DOCS_ROOT.glob("Internal_URLs*"):
        if p.is_file():
            return p
    return None

def init_db(conn: sqlite3.Connection) -> None:
    conn.execute("PRAGMA journal_mode=WAL;")
    conn.execute("""
      CREATE TABLE IF NOT EXISTS docs_meta (
        path TEXT PRIMARY KEY,
        mtime INTEGER NOT NULL
      );
    """)
    conn.execute("""
      CREATE VIRTUAL TABLE IF NOT EXISTS docs_fts USING fts5(
        path, page, text,
        tokenize='porter'
      );
    """)
    conn.execute("""
      CREATE TABLE IF NOT EXISTS docs_urls (
        path TEXT PRIMARY KEY,
        url TEXT NOT NULL
      );
    """)
    conn.commit()

def parse_internal_urls(text: str) -> dict[str, str]:
    text = text.strip()
    if not text:
        return {}

    # JSON object or JSON array
    try:
        data = json.loads(text)
        if isinstance(data, dict):
            return {str(k).strip(): str(v).strip() for k, v in data.items() if str(k).strip() and str(v).strip()}
        if isinstance(data, list):
            out = {}
            for row in data:
                if isinstance(row, dict) and "path" in row and "url" in row:
                    p = str(row["path"]).strip()
                    u = str(row["url"]).strip()
                    if p and u:
                        out[p] = u
            return out
    except Exception:
        pass

    # CSV / pipe / arrow / colon lines
    out: dict[str, str] = {}
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or line.startswith("//"):
            continue
        line = re.sub(r"^\s*[-*]\s*", "", line)

        for delim in ("|", ",", "->", "—", ":", "\t"):
            if delim in line:
                left, right = [x.strip() for x in line.split(delim, 1)]
                if left and right.startswith("http"):
                    out[left] = right
                break
    return out

def sync_urls_table(conn: sqlite3.Connection) -> None:
    f = find_internal_urls_file()
    conn.execute("DELETE FROM docs_urls")
    if not f:
        conn.commit()
        print("[URLS] none found")
        return

    text = f.read_text(encoding="utf-8", errors="ignore")
    mapping = parse_internal_urls(text)
    for path, url in mapping.items():
        conn.execute("INSERT OR REPLACE INTO docs_urls(path, url) VALUES (?, ?)", (path, url))
    conn.commit()
    print(f"[URLS] loaded={len(mapping)} from={f}")

def index_pdf(conn: sqlite3.Connection, file_path: Path, rel_path: str) -> bool:
    mtime = int(file_path.stat().st_mtime)
    row = conn.execute("SELECT mtime FROM docs_meta WHERE path=?", (rel_path,)).fetchone()
    if row and row[0] == mtime:
        return False

    conn.execute("DELETE FROM docs_fts WHERE path=?", (rel_path,))

    doc = fitz.open(file_path)
    for i, page in enumerate(doc, start=1):
        text = page.get_text("text") or ""
        text = " ".join(text.split())
        if text.strip():
            conn.execute("INSERT INTO docs_fts(path, page, text) VALUES (?, ?, ?)", (rel_path, str(i), text))

    conn.execute("INSERT OR REPLACE INTO docs_meta(path, mtime) VALUES (?, ?)", (rel_path, mtime))
    conn.commit()
    return True

def index_text_file(conn: sqlite3.Connection, file_path: Path, rel_path: str) -> bool:
    mtime = int(file_path.stat().st_mtime)
    row = conn.execute("SELECT mtime FROM docs_meta WHERE path=?", (rel_path,)).fetchone()
    if row and row[0] == mtime:
        return False

    conn.execute("DELETE FROM docs_fts WHERE path=?", (rel_path,))
    text = file_path.read_text(encoding="utf-8", errors="ignore")
    text = " ".join(text.split())
    if text.strip():
        conn.execute("INSERT INTO docs_fts(path, page, text) VALUES (?, ?, ?)", (rel_path, "1", text))

    conn.execute("INSERT OR REPLACE INTO docs_meta(path, mtime) VALUES (?, ?)", (rel_path, mtime))
    conn.commit()
    return True

def prune_deleted(conn: sqlite3.Connection, existing_rel_paths: set[str]) -> int:
    rows = conn.execute("SELECT path FROM docs_meta").fetchall()
    removed = 0
    for (path,) in rows:
        if path not in existing_rel_paths:
            conn.execute("DELETE FROM docs_fts WHERE path=?", (path,))
            conn.execute("DELETE FROM docs_meta WHERE path=?", (path,))
            conn.execute("DELETE FROM docs_urls WHERE path=?", (path,))
            removed += 1
    conn.commit()
    return removed

def main() -> None:
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(DB_PATH))
    init_db(conn)

    sync_urls_table(conn)

    scanned = 0
    changed = 0
    existing = set()

    for p in DOCS_ROOT.rglob("*"):
        if not p.is_file():
            continue
        ext = p.suffix.lower()
        if ext not in (".pdf", ".md", ".txt"):
            continue

        scanned += 1
        rel = str(p.relative_to(DOCS_ROOT))
        existing.add(rel)

        try:
            if ext == ".pdf":
                if index_pdf(conn, p, rel):
                    changed += 1
            else:
                if index_text_file(conn, p, rel):
                    changed += 1
        except Exception as e:
            print(f"[INDEX ERROR] {rel}: {e}")

    removed = prune_deleted(conn, existing)
    print(f"[OK] scanned={scanned} changed={changed} removed={removed} db={DB_PATH}")
    conn.close()

if __name__ == "__main__":
    t0 = time.time()
    main()
    print(f"[DONE] {time.time()-t0:.2f}s")
