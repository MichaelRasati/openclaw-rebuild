export default function (api: any) {
  const sanitizeDisplayName = (value: unknown, fallbackPath: string): string => {
    const raw = String(value ?? "").trim() || fallbackPath;
    return raw.replace(/\.pdf$/i, "").trim();
  };

  const isCatalogQuery = (query: string): boolean => {
    const q = query.toLowerCase();
    const words = (q.match(/[a-z0-9_]+/g) || []);
    if (!words.length) return false;
    const generic = new Set([
      "what","which","show","list","all","available",
      "file","files","doc","docs","document","documents","source","sources",
      "can","use","using","you","we","i","my","our","have","has",
      "right","now","current","currently",
    ]);
    const meaningful = words.filter((w) => !generic.has(w));
    return meaningful.length === 0 && words.some((w) => generic.has(w));
  };

  api.registerTool(
    {
      name: "docsearch",
      description:
        "Company docs tool. op=files suggests matching docs by filename/path. op=search searches content (optional path filter). op=page reads one PDF page.",
      parameters: {
        type: "object",
        additionalProperties: false,
        properties: {
          op: { type: "string", enum: ["files", "search", "page"] },
          query: { type: "string" },
          k: { type: "integer", minimum: 1, maximum: 10 },
          path: { type: "string" },
          page: { type: "integer", minimum: 1 },
          maxChars: { type: "integer", minimum: 500, maximum: 12000 }
        },
        required: ["op"]
      },
      async execute(_id: string, params: any) {
        const cfg = api?.config?.plugins?.entries?.docsearch?.config || {};
        const baseUrl = String(cfg.baseUrl || "http://127.0.0.1:7777").replace(/\/+$/, "");
        const k = typeof params.k === "number" ? params.k : (cfg.defaultK ?? 6);

        if (params.op === "files") {
          const q = String(params.query ?? "").trim();
          if (!q) return { content: [{ type: "text", text: "NO_FILES" }] };
          const catalog = isCatalogQuery(q);
          const url = catalog
            ? `${baseUrl}/files?q=${encodeURIComponent(q)}&all_docs=1`
            : `${baseUrl}/files?q=${encodeURIComponent(q)}&k=${k}`;
          const res = await fetch(url);
          const data = await res.json();
          const results = Array.isArray(data?.results) ? data.results : [];
          if (!results.length) return { content: [{ type: "text", text: "NO_FILES" }] };

          const out = results.map((r: any, i: number) => {
            const p = String(r.path ?? "");
            const display = sanitizeDisplayName(r.display_name, p);
            const u = r.internal_url ? ` — ${r.internal_url}` : "";
            return `${i + 1}) ${display}${u}\n   doc_path: ${p}`;
          }).join("\n");

          return { content: [{ type: "text", text: out }] };
        }

        if (params.op === "search") {
          const q = String(params.query ?? "").trim();
          if (!q) return { content: [{ type: "text", text: "NO_HITS" }] };

          const path = params.path ? String(params.path).trim() : "";
          const pathParam = path ? `&path=${encodeURIComponent(path)}` : "";
          const url = `${baseUrl}/search?q=${encodeURIComponent(q)}&k=${k}${pathParam}`;

          const res = await fetch(url);
          const data = await res.json();
          const results = Array.isArray(data?.results) ? data.results : [];
          if (!results.length) return { content: [{ type: "text", text: "NO_HITS" }] };

          const out = results.map((r: any, i: number) => {
            const p = String(r.path ?? "");
            const display = sanitizeDisplayName(r.display_name, p);
            const page = Number(r.page ?? 0);
            const snip = String(r.snippet ?? "");
            const u = r.internal_url ? ` — ${r.internal_url}` : "";
            return `${i + 1}) ${display} (p. ${page})${u}\n   doc_path: ${p}\n   ${snip}`;
          }).join("\n");

          return { content: [{ type: "text", text: out }] };
        }

        if (params.op === "page") {
          const path = String(params.path ?? "").trim();
          const page = Number(params.page ?? 0);
          if (!path || !page) return { content: [{ type: "text", text: "" }] };

          const maxChars = typeof params.maxChars === "number" ? params.maxChars : 4000;
          const url = `${baseUrl}/page?path=${encodeURIComponent(path)}&page=${page}&max_chars=${maxChars}`;
          const res = await fetch(url);
          const data = await res.json();
          return { content: [{ type: "text", text: String(data?.text ?? "") }] };
        }

        return { content: [{ type: "text", text: "" }] };
      }
    },
    { optional: true }
  );
}
