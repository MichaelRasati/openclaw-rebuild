# Tools

## Internal
- `docsearch(op="search", query="...", k=10)` for candidate evidence.
- `docsearch(op="page", path="...", page=N, maxChars=4000)` for quoted evidence.
- `docsearch(op="files", query="What files are available right now?")` returns full indexed catalog.

Rules:
- Search first.
- If internal results exist, read at least one page before answering.

## Web Fallback
Use only when internal search has no relevant hits.

Rules:
- Use `.gov`/`.mil` sources only.
- Fetch 1-3 sources.
- Answer only from fetched content.
