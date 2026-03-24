import os
import re
import json
import sqlite3
from pathlib import Path
import fitz
from fastapi import FastAPI, Query, HTTPException

DOCS_ROOT = Path(os.environ.get("DOCS_ROOT", str(Path.home() / ".openclaw/workspace-docs/docs")))
DB_PATH = Path(os.environ.get("DOCS_INDEX_DB", str(Path.home() / ".openclaw/workspace-docs/docsvc/index.sqlite")))
INTERNAL_URLS_PATH = os.environ.get("INTERNAL_URLS_PATH")

app = FastAPI()

def connect():
    conn = sqlite3.connect(str(DB_PATH))
    conn.row_factory = sqlite3.Row
    return conn

STOP = {
    "the","a","an","and","or","to","of","for","in","on","with",
    "what","where","how","are","is","do","does","show","tell","me",
    "can","use","using","available","list","all","which","files","file",
    "docs","doc","document","documents","source","sources",
    "you","i","we","us","my","our",
    "have","has",
    "right","now","current","currently",
}

GENERIC_FILE_WORDS = {
    "file","files","doc","docs","document","documents","source","sources",
    "available","list","catalog","show","what","which","can","use","using","all",
    "you","i","we","us","my","our",
    "have","has",
    "right","now","current","currently",
}

def _tokens(q: str) -> list[str]:
    toks = re.findall(r"[A-Za-z0-9_]+", q.lower())
    toks = [t for t in toks if t not in STOP]
    return toks[:12]

def _prefix_stem(tok: str) -> str:
    if tok.endswith("ing") and len(tok) > 5:
        tok = tok[:-3]
    elif tok.endswith("ed") and len(tok) > 4:
        tok = tok[:-2]
    elif tok.endswith("s") and len(tok) > 4:
        tok = tok[:-1]
    return tok + "*"

def _fts_query(q: str) -> str:
    # honor explicit FTS expressions
    if any(x in q for x in ['*', '"', " OR ", " AND ", " NOT "]):
        return q.strip()

    toks = _tokens(q)
    if not toks:
        return ""
    stems = [_prefix_stem(t) for t in toks]
    return " OR ".join(stems)

# -----------------------
# Internal URL mapping (hot-loaded)
# -----------------------
_url_cache = {"file": None, "mtime": None, "by_path": {}, "by_name": {}}


def _default_display_name(repo_rel_path: str) -> str:
    base = Path(repo_rel_path).name
    stem = re.sub(r"\.[Pp][Dd][Ff]$", "", base)
    stem = stem.replace("_", " ")
    stem = re.sub(r"\s+", " ", stem).strip()
    return stem or base

def _is_non_document_url(url: str) -> bool:
    u = url.strip().lower()
    if not u:
        return True
    # Folder links are not valid for page-specific citations.
    if "drive.google.com/drive/folders/" in u:
        return True
    return False

def _find_internal_urls_file() -> Path | None:
    if INTERNAL_URLS_PATH:
        p = Path(INTERNAL_URLS_PATH).expanduser()
        return p if p.exists() else None

    # common names
    candidates = [
        DOCS_ROOT / "Internal_URLs.json5",
        DOCS_ROOT / "Internal_URLs.json",
        DOCS_ROOT / "Internal_URLs",
        DOCS_ROOT / "internal_urls.json",
        DOCS_ROOT / "internal_urls.csv",
    ]
    for p in candidates:
        if p.exists():
            return p

    for p in DOCS_ROOT.rglob("Internal_URLs*"):
        if p.is_file():
            return p
    return None

def _parse_internal_urls_text(text: str) -> dict[str, dict[str, str]]:
    text = text.strip()
    if not text:
        return {}

    # JSON first
    try:
        data = json.loads(text)
        if isinstance(data, dict):
            out = {}
            for k, v in data.items():
                if not isinstance(k, str):
                    continue
                path = k.strip()
                if not path:
                    continue
                if isinstance(v, str):
                    url = v.strip()
                    if url:
                        out[path] = {"url": url}
                    continue
                if isinstance(v, dict):
                    raw_url = v.get("url")
                    raw_label = (
                        v.get("label")
                        or v.get("display_name")
                        or v.get("title")
                        or v.get("name")
                    )
                    if isinstance(raw_url, str) and raw_url.strip():
                        item = {"url": raw_url.strip()}
                        if isinstance(raw_label, str) and raw_label.strip():
                            item["label"] = raw_label.strip()
                        out[path] = item
            return out
        if isinstance(data, list):
            out = {}
            for row in data:
                if isinstance(row, dict):
                    p = row.get("path")
                    u = row.get("url")
                    label = row.get("label") or row.get("display_name") or row.get("title") or row.get("name")
                    if isinstance(p, str) and isinstance(u, str) and p.strip() and u.strip():
                        item = {"url": u.strip()}
                        if isinstance(label, str) and label.strip():
                            item["label"] = label.strip()
                        out[p.strip()] = item
            return out
    except Exception:
        pass

    # line parsing: path|url, path,url, path->url, path:url
    out: dict[str, dict[str, str]] = {}
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or line.startswith("//"):
            continue
        line = re.sub(r"^\s*[-*]\s*", "", line)
        for delim in ("|", ",", "->", "—", ":", "\t"):
            if delim in line:
                left, right = [x.strip() for x in line.split(delim, 1)]
                if left and right.startswith("http"):
                    out[left] = {"url": right}
                break
    return out

def _load_urls_if_needed():
    f = _find_internal_urls_file()
    if not f:
        _url_cache.update({"file": None, "mtime": None, "by_path": {}, "by_name": {}})
        return

    mtime = int(f.stat().st_mtime)
    if _url_cache["file"] == str(f) and _url_cache["mtime"] == mtime:
        return

    mapping = _parse_internal_urls_text(f.read_text(encoding="utf-8", errors="ignore"))
    by_path = {}
    by_name = {}
    for key, meta in mapping.items():
        norm = key.strip().lstrip("./")
        label = str(meta.get("label", "")).strip() or _default_display_name(norm)
        raw_url = str(meta.get("url", "")).strip()
        url = None if _is_non_document_url(raw_url) else (raw_url or None)
        entry = {"url": url, "display_name": label}
        by_path[norm] = entry
        by_name[Path(norm).name] = entry

    _url_cache.update({"file": str(f), "mtime": mtime, "by_path": by_path, "by_name": by_name})

def doc_meta_for_path(repo_rel_path: str) -> dict[str, str]:
    _load_urls_if_needed()
    p = repo_rel_path.lstrip("./")
    entry = _url_cache["by_path"].get(p) or _url_cache["by_name"].get(Path(p).name)
    if isinstance(entry, dict):
        raw_url = entry.get("url")
        clean_url = raw_url.strip() if isinstance(raw_url, str) else None
        return {
            "internal_url": clean_url or None,
            "display_name": str(entry.get("display_name", "")).strip() or _default_display_name(p),
        }
    return {"internal_url": None, "display_name": _default_display_name(p)}

# -----------------------
# SQL helpers
# -----------------------
def _fts_match(conn, mq: str, k: int, only_path: str | None):
    if only_path:
        return conn.execute(
            """
            SELECT docs_fts.path, docs_fts.page,
                   snippet(docs_fts, 2, '[', ']', '…', 18) AS snip
            FROM docs_fts
            WHERE docs_fts MATCH ?
              AND docs_fts.path = ?
            LIMIT ?
            """,
            (mq, only_path, k),
        ).fetchall()

    return conn.execute(
        """
        SELECT docs_fts.path, docs_fts.page,
               snippet(docs_fts, 2, '[', ']', '…', 18) AS snip
        FROM docs_fts
        WHERE docs_fts MATCH ?
        LIMIT ?
        """,
        (mq, k),
    ).fetchall()

def _file_candidates(conn, q: str, k: int):
    """
    Filename/path matching against docs_meta.
    Attempts:
      1) AND of LIKE tokens
      2) OR of LIKE tokens
      3) LIKE full string
    """
    toks = _tokens(q)
    qlow = q.lower().strip()

    words = re.findall(r"[A-Za-z0-9_]+", qlow)
    meaningful = [w for w in words if w not in STOP and w not in GENERIC_FILE_WORDS]
    is_catalog_query = bool(words) and not meaningful and any(w in GENERIC_FILE_WORDS for w in words)

    if is_catalog_query:
        rows = conn.execute("SELECT path FROM docs_meta ORDER BY lower(path) LIMIT ?", (k,)).fetchall()
        return [r["path"] for r in rows]

    rows = []
    if toks:
        where_and = " AND ".join(["lower(path) LIKE ?"] * len(toks))
        params = [f"%{t}%" for t in toks]
        rows = conn.execute(
            f"SELECT path FROM docs_meta WHERE {where_and} ORDER BY length(path) LIMIT ?",
            (*params, k),
        ).fetchall()

        if not rows:
            where_or = " OR ".join(["lower(path) LIKE ?"] * len(toks))
            rows = conn.execute(
                f"SELECT path FROM docs_meta WHERE {where_or} ORDER BY length(path) LIMIT ?",
                (*params, k),
            ).fetchall()

    if not rows and qlow:
        rows = conn.execute(
            "SELECT path FROM docs_meta WHERE lower(path) LIKE ? ORDER BY length(path) LIMIT ?",
            (f"%{qlow}%", k),
        ).fetchall()

    if not rows and (is_catalog_query or not toks):
        rows = conn.execute("SELECT path FROM docs_meta ORDER BY lower(path) LIMIT ?", (k,)).fetchall()

    return [r["path"] for r in rows]

# -----------------------
# API
# -----------------------
@app.get("/health")
def health():
    _load_urls_if_needed()
    return {
        "ok": True,
        "db": str(DB_PATH),
        "db_exists": DB_PATH.exists(),
        "docs_root": str(DOCS_ROOT),
        "docs_root_exists": DOCS_ROOT.exists(),
        "internal_urls_file": _url_cache["file"],
        "internal_urls_loaded": len(_url_cache["by_path"]),
    }

@app.get("/files")
def files(
    q: str = Query(..., min_length=2),
    k: int = Query(8, ge=1, le=500),
    all_docs: bool = Query(False),
):
    if not DB_PATH.exists():
        return {"results": [], "error": "index db missing"}

    conn = connect()
    try:
        if all_docs:
            rows = conn.execute("SELECT path FROM docs_meta ORDER BY lower(path)").fetchall()
            paths = [r["path"] for r in rows]
        else:
            paths = _file_candidates(conn, q, k)
    finally:
        conn.close()

    results = []
    for p in paths:
        meta = doc_meta_for_path(p)
        results.append({
            "path": p,
            "display_name": meta["display_name"],
            "internal_url": meta["internal_url"],
        })
    return {"results": results}

@app.get("/search")
def search(
    q: str = Query(..., min_length=2),
    k: int = Query(6, ge=1, le=20),
    path: str | None = None,
):
    if not DB_PATH.exists():
        return {"results": [], "error": "index db missing"}

    mq = _fts_query(q)
    if not mq:
        return {"results": []}

    conn = connect()
    rows = []
    used = None
    err = None

    try:
        rows = _fts_match(conn, mq, k, path)
        used = mq
    except sqlite3.OperationalError as e:
        err = str(e)
        rows = []

    if not rows:
        toks = _tokens(q)
        if toks:
            mq2 = _prefix_stem(toks[0])
            try:
                rows = _fts_match(conn, mq2, k, path)
                used = mq2
                err = None
            except sqlite3.OperationalError as e:
                err = str(e)

    conn.close()

    results = []
    for r in rows:
        p = r["path"]
        meta = doc_meta_for_path(p)
        results.append({
            "path": p,
            "display_name": meta["display_name"],
            "page": int(r["page"]),
            "snippet": r["snip"],
            "internal_url": meta["internal_url"],
            "match": used
        })

    out = {"results": results}
    if err and not results:
        out["error"] = err
        out["match"] = used
    return out

@app.get("/page")
def page(path: str, page: int, max_chars: int = Query(4000, ge=200, le=12000)):
    rel = Path(path)
    full = (DOCS_ROOT / rel).resolve()
    if not str(full).startswith(str(DOCS_ROOT.resolve())):
        raise HTTPException(status_code=400, detail="invalid path")
    if not full.exists() or not full.is_file():
        raise HTTPException(status_code=404, detail="file not found")

    with fitz.open(full) as doc:
        if page < 1 or page > doc.page_count:
            raise HTTPException(status_code=400, detail="page out of range")
        txt = doc.load_page(page - 1).get_text("text") or ""
    txt = " ".join(txt.split())
    return {"path": path, "page": page, "text": txt[:max_chars]}
