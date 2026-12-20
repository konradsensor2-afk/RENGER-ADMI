#!/usr/bin/env node
// SK NEXILIS · RENGER RC 1.3 · RENGER Storage Agent
// Mały serwer plików uruchamiany NA SERWERZE SK NEXILIS. Udostępnia funkcji storage-gateway
// katalog lokalny albo zamontowany udział NAS / SMB – bez ujawniania danych logowania do NAS.
//
//  * Bez zależności (Node.js ≥ 18). Linux, Windows Server (ścieżki UNC \\NAS\RENGER działają natywnie), Docker.
//  * Każde żądanie podpisane HMAC-SHA256 (klucz RENGER_AGENT_KEY ≥ 32 znaki), okno czasowe 5 min, ochrona przed powtórzeniem.
//  * Zapis atomowy (plik tymczasowy → rename), weryfikacja SHA256 treści, blokada wyjścia poza katalog główny.
//  * HTTPS: RENGER_AGENT_TLS_CERT + RENGER_AGENT_TLS_KEY. Bez nich nasłuch tylko na 127.0.0.1 (za odwrotnym proxy z HTTPS).
//
// Zmienne: RENGER_AGENT_ROOT (katalog/udział), RENGER_AGENT_KEY, RENGER_AGENT_PORT (8787), RENGER_AGENT_HOST,
//          RENGER_AGENT_MAX_MB (160), RENGER_AGENT_TLS_CERT, RENGER_AGENT_TLS_KEY, RENGER_AGENT_LOG (ścieżka dziennika)
import http from "node:http";
import https from "node:https";
import fs from "node:fs";
import fsp from "node:fs/promises";
import path from "node:path";
import crypto from "node:crypto";

export const VERSION = "1.3.0";

export function createAgent(opts = {}) {
  const root = path.resolve(opts.root ?? process.env.RENGER_AGENT_ROOT ?? "");
  const key = opts.key ?? process.env.RENGER_AGENT_KEY ?? "";
  const maxBytes = (Number(opts.maxMb ?? process.env.RENGER_AGENT_MAX_MB ?? 160)) * 1024 * 1024;
  const logFile = opts.log ?? process.env.RENGER_AGENT_LOG ?? null;
  if (!root || root === path.parse(root).root) throw new Error("RENGER_AGENT_ROOT: podaj katalog magazynu (nie katalog główny dysku)");
  if (key.length < 32) throw new Error("RENGER_AGENT_KEY: klucz musi mieć co najmniej 32 znaki");
  fs.mkdirSync(root, { recursive: true });
  const seen = new Map(); // podpis → czas (ochrona przed powtórzeniem żądania)

  const log = (level, msg, extra = {}) => {
    const line = JSON.stringify({ at: new Date().toISOString(), level, msg, ...extra });
    if (logFile) fs.appendFile(logFile, line + "\n", () => {}); else if (level !== "debug") console.log(line);
  };
  const send = (res, status, body, headers = {}) => {
    const b = typeof body === "string" || body instanceof Buffer ? body : JSON.stringify(body);
    res.writeHead(status, { "content-type": typeof body === "object" && !(body instanceof Buffer) ? "application/json" : (headers["content-type"] ?? "text/plain"),
      "cache-control": "no-store", "x-renger-agent": VERSION, ...headers });
    res.end(b);
  };
  const resolveKey = (rel) => {
    if (!/^[A-Za-z0-9][A-Za-z0-9._/-]*$/.test(rel) || rel.length > 500 || /(^|\/)\.\.?(\/|$)/.test(rel) || rel.includes("//")) return null;
    const full = path.resolve(root, ...rel.split("/"));
    if (full !== root && !full.startsWith(root + path.sep)) return null;
    return full;
  };
  const verify = (req, pathname, bodySha) => {
    const date = req.headers["x-renger-date"]; const auth = req.headers["authorization"] ?? "";
    if (!date || !/^\d{13}$/.test(String(date))) return "Brak lub zły znacznik czasu";
    if (Math.abs(Date.now() - Number(date)) > 300_000) return "Żądanie przeterminowane (sprawdź zegar serwera)";
    if (req.headers["x-renger-content-sha256"] !== bodySha) return "Suma treści nie zgadza się";
    const m = /^RENGER-HMAC ([0-9a-f]{64})$/.exec(auth); if (!m) return "Brak podpisu";
    const expected = crypto.createHmac("sha256", key).update([req.method, pathname, date, bodySha].join("\n")).digest("hex");
    if (!crypto.timingSafeEqual(Buffer.from(expected), Buffer.from(m[1]))) return "Nieprawidłowy podpis";
    const now = Date.now();
    for (const [s, t] of seen) if (now - t > 310_000) seen.delete(s);
    if (seen.has(m[1])) return "Powtórzone żądanie";
    seen.set(m[1], now);
    return null;
  };
  const readBody = (req) => new Promise((resolve, reject) => {
    const chunks = []; let size = 0;
    req.on("data", (c) => { size += c.length; if (size > maxBytes) { reject(Object.assign(new Error("Plik za duży"), { status: 413 })); req.destroy(); } else chunks.push(c); });
    req.on("end", () => resolve(Buffer.concat(chunks))); req.on("error", reject);
  });

  const handler = async (req, res) => {
    const t0 = Date.now();
    try {
      const u = new URL(req.url, "http://agent");
      const pathname = u.pathname;
      const body = ["PUT", "POST"].includes(req.method) ? await readBody(req) : Buffer.alloc(0);
      const bodySha = crypto.createHash("sha256").update(body).digest("hex");
      const err = verify(req, pathname, bodySha);
      if (err) { log("warning", "odrzucone żądanie", { method: req.method, path: pathname, reason: err, ip: req.socket.remoteAddress }); return send(res, 401, { error: err }); }

      if (pathname === "/v1/health" && req.method === "GET") {
        let free = null, total = null;
        try { const s = await fsp.statfs(root); free = s.bavail * s.bsize; total = s.blocks * s.bsize; } catch { /* starsze Node / niektóre udziały */ }
        const probe = path.join(root, `.renger_probe_${process.pid}`);
        let writable = true; try { await fsp.writeFile(probe, "ok"); await fsp.unlink(probe); } catch { writable = false; }
        return send(res, 200, { ok: writable, version: VERSION, writable, free_bytes: free, total_bytes: total, time: new Date().toISOString() });
      }
      if (!pathname.startsWith("/v1/o/")) return send(res, 404, { error: "Nieznany adres" });
      const rel = decodeURIComponent(pathname.slice("/v1/o/".length));
      const full = resolveKey(rel);
      if (!full) return send(res, 400, { error: "Nieprawidłowa nazwa pliku" });

      switch (req.method) {
        case "PUT": {
          await fsp.mkdir(path.dirname(full), { recursive: true });
          const tmp = `${full}.tmp-${crypto.randomUUID()}`;
          await fsp.writeFile(tmp, body, { flag: "wx" });
          const fh = await fsp.open(tmp, "r+"); await fh.sync(); await fh.close();
          await fsp.rename(tmp, full);
          await fsp.writeFile(`${full}.meta.json`, JSON.stringify({ sha256: bodySha, mime: req.headers["content-type"] ?? "application/octet-stream", size: body.length, at: new Date().toISOString() }));
          log("info", "zapis", { key: rel, size: body.length, ms: Date.now() - t0 });
          return send(res, 201, { ok: true, sha256: bodySha, size: body.length });
        }
        case "GET": case "HEAD": {
          let st; try { st = await fsp.stat(full); } catch { return send(res, 404, req.method === "HEAD" ? "" : { error: "Brak pliku" }); }
          if (!st.isFile()) return send(res, 404, { error: "Brak pliku" });
          let mime = "application/octet-stream";
          try { mime = JSON.parse(await fsp.readFile(`${full}.meta.json`, "utf8")).mime ?? mime; } catch { /* brak metadanych */ }
          if (req.method === "HEAD") { res.writeHead(200, { "content-length": st.size, "content-type": mime }); return res.end(); }
          return send(res, 200, await fsp.readFile(full), { "content-type": mime });
        }
        case "DELETE": {
          await fsp.rm(full, { force: true }); await fsp.rm(`${full}.meta.json`, { force: true });
          log("info", "usunięcie", { key: rel });
          return send(res, 200, { ok: true });
        }
        default: return send(res, 405, { error: "Niedozwolona metoda" });
      }
    } catch (e) {
      log("error", e.message);
      return send(res, e.status ?? 500, { error: e.status ? e.message : "Błąd agenta" });
    }
  };
  return { handler, root };
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === path.resolve(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1"));
if (isMain) {
  const { handler, root } = createAgent();
  const port = Number(process.env.RENGER_AGENT_PORT ?? 8787);
  const cert = process.env.RENGER_AGENT_TLS_CERT, keyFile = process.env.RENGER_AGENT_TLS_KEY;
  let server, host;
  if (cert && keyFile) {
    server = https.createServer({ cert: fs.readFileSync(cert), key: fs.readFileSync(keyFile), minVersion: "TLSv1.2" }, handler);
    host = process.env.RENGER_AGENT_HOST ?? "0.0.0.0";
  } else {
    server = http.createServer(handler);
    host = process.env.RENGER_AGENT_HOST ?? "127.0.0.1";
    if (!["127.0.0.1", "localhost", "::1"].includes(host) && process.env.RENGER_AGENT_ALLOW_HTTP !== "1") {
      console.error("Bez certyfikatu TLS agent nasłuchuje tylko lokalnie. Ustaw RENGER_AGENT_TLS_CERT/KEY albo uruchom za proxy HTTPS.");
      process.exit(2);
    }
  }
  server.requestTimeout = 120_000;
  server.listen(port, host, () => console.log(`RENGER Storage Agent ${VERSION} · ${cert ? "https" : "http"}://${host}:${port} · magazyn: ${root}`));
}
