// Pliki (zdjęcia, PDF): na dysku serwera, opis i uprawnienia w bazie (RLS na storage.objects). Punkty zgodne z Supabase Storage.
import fs from "node:fs";
import path from "node:path";
import { randomUUID } from "node:crypto";
const E = (status, message, error = "Error") => { throw Object.assign(new Error(message), { plik: true, status, error }); };
export class Pliki {
  constructor(baza, dir, konta) { this.b = baza; this.dir = dir; this.k = konta; fs.mkdirSync(path.join(dir, "tmp"), { recursive: true }); }
  /** Na dysku nazwą jest identyfikator, nie ścieżka od użytkownika. */
  sciezka(id) { return path.join(this.dir, id.slice(0, 2), id); }
  nazwa(cz) { const n = cz.map(decodeURIComponent).join("/"); if (!n || n.length > 500 || /[\u0000-\u001f\\]/.test(n) || n.split("/").some(x => !x || x === "." || x === "..")) E(400, "Nieprawidłowa nazwa pliku", "InvalidKey"); return n; }
  async znajdz(claims, kosz, n) { return this.b.jako(claims, async t => (await t.query("select * from storage.objects where bucket_id=$1 and name=$2", [kosz, n])).rows[0]); }
  async zapisz(claims, kosz, n, tresc, typ, nadpisz) {
    const k = (await this.b.q("select * from storage.buckets where id=$1", [kosz]))[0]; if (!k) E(404, "Nie ma takiego magazynu", "Bucket not found");
    if (k.file_size_limit && tresc.length > Number(k.file_size_limit)) E(413, "Plik jest za duży", "Payload too large");
    typ = String(typ || "application/octet-stream").split(";")[0].trim().toLowerCase(); if (k.allowed_mime_types && !k.allowed_mime_types.includes(typ)) E(415, "Niedozwolony rodzaj pliku: " + typ, "invalid_mime_type");
    const tmp = path.join(this.dir, "tmp", randomUUID()); await fs.promises.writeFile(tmp, tresc, { flush: true });
    try {
      const meta = JSON.stringify({ mimetype: typ, size: tresc.length, cacheControl: "max-age=3600" });
      const r = await this.b.jako(claims, async t => (await t.query(`insert into storage.objects(bucket_id,name,metadata) values ($1,$2,$3) ${nadpisz ? "on conflict (bucket_id,name) do update set metadata=excluded.metadata, updated_at=now()" : ""} returning id`, [kosz, n, meta])).rows[0]);
      const cel = this.sciezka(r.id); fs.mkdirSync(path.dirname(cel), { recursive: true }); await fs.promises.rename(tmp, cel); return { Id: r.id, Key: kosz + "/" + n };
    } catch (e) { await fs.promises.rm(tmp, { force: true }); if (e.code === "23505") E(409, "Plik już istnieje", "Duplicate"); if (e.code === "42501") E(403, "Brak uprawnień do zapisu pliku", "Unauthorized"); throw e; }
  }
  async usun(claims, kosz, nazwy) {
    const r = await this.b.jako(claims, async t => (await t.query("delete from storage.objects where bucket_id=$1 and name = any(select jsonb_array_elements_text($2::text::jsonb)) returning *", [kosz, JSON.stringify(nazwy)])).rows);
    for (const x of r) await fs.promises.rm(this.sciezka(x.id), { force: true }); return r;
  }
  plik(o) { const f = this.sciezka(o.id); if (!fs.existsSync(f)) E(404, "Brak pliku na dysku serwera", "not_found"); return { plik: f, typ: o.metadata?.mimetype || "application/octet-stream", nazwa: o.name.split("/").pop() }; }
  async obsluz(req, claims) {
    const cz = req.url.pathname.replace(/^\/storage\/v1\/?/, "").split("/"); if (cz[0] !== "object") E(404, "Nieobsługiwane");
    const m = req.metoda, json = () => { try { return JSON.parse(req.tresc.toString("utf8") || "{}"); } catch { E(400, "Nieprawidłowy JSON"); } };
    if (cz[1] === "sign" && m === "GET") { const p = this.k.odczytaj(req.url.searchParams.get("token")), n = this.nazwa(cz.slice(3)); if (p?.plik !== cz[2] + "/" + n) E(400, "Link wygasł", "InvalidJWT");
      const o = (await this.b.q("select * from storage.objects where bucket_id=$1 and name=$2", [cz[2], n]))[0]; if (!o) E(404, "Nie ma takiego pliku", "not_found"); return this.plik(o); }
    if (!claims?.sub && claims?.role !== "service_role") E(401, "Zaloguj się ponownie", "Unauthorized");
    if (cz[1] === "sign" && m === "POST") { const n = this.nazwa(cz.slice(3)), o = await this.znajdz(claims, cz[2], n); if (!o) E(404, "Nie ma takiego pliku", "not_found");
      const t = this.k.podpisz({ plik: cz[2] + "/" + n, exp: Math.floor(Date.now() / 1000) + Math.min(Math.max(Number(json().expiresIn) || 300, 1), 86400) }); return { signedURL: `/object/sign/${cz[2]}/${n.split("/").map(encodeURIComponent).join("/")}?token=${t}` }; }
    if (cz[1] === "list" && m === "POST") { const b = json(), pre = String(b.prefix || "").replace(/^\/+|\/+$/g, ""), p = pre ? pre + "/" : "";
      const r = await this.b.jako(claims, async t => (await t.query("select id,name,metadata,created_at,updated_at from storage.objects where bucket_id=$1 and starts_with(name,$2) order by name desc limit 2000", [cz[2], p])).rows);
      const w = new Map(); for (const o of r) { const reszta = o.name.slice(p.length), i = reszta.indexOf("/"); if (i < 0) w.set(reszta, { ...o, name: reszta }); else if (!w.has(reszta.slice(0, i))) w.set(reszta.slice(0, i), { name: reszta.slice(0, i), id: null, metadata: null, created_at: null, updated_at: null }); }
      const kol = ["name", "created_at", "updated_at"].includes(b.sortBy?.column) ? b.sortBy.column : "name", l = [...w.values()].sort((x, y) => String(x[kol]).localeCompare(String(y[kol]))); if (b.sortBy?.order === "desc") l.reverse(); return l.slice(b.offset || 0, (b.offset || 0) + Math.min(b.limit || 100, 1000)); }
    if (m === "DELETE" && cz.length === 2) return this.usun(claims, cz[1], (json().prefixes || []).map(x => this.nazwa(String(x).split("/").map(encodeURIComponent))));
    if (m === "GET") { const c = cz[1] === "authenticated" ? cz.slice(2) : cz.slice(1), o = await this.znajdz(claims, c[0], this.nazwa(c.slice(1))); if (!o) E(400, "Object not found", "not_found"); return this.plik(o); }
    if (m === "POST" || m === "PUT") { const n = this.nazwa(cz.slice(2)); let t = req.tresc, typ = req.naglowki["content-type"];
      if (/^multipart\/form-data/i.test(typ || "")) { const f = await new Response(t, { headers: { "content-type": typ } }).formData(), p = [...f.values()].find(x => typeof x === "object"); if (!p) E(400, "Brak pliku"); t = Buffer.from(await p.arrayBuffer()); typ = p.type; }
      return this.zapisz(claims, cz[1], n, t, typ, m === "PUT" || String(req.naglowki["x-upsert"]) === "true"); }
    E(405, "Nieobsługiwana metoda");
  }
}
