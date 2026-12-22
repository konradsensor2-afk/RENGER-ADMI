// Dane: podzbiór PostgREST używany przez programy RENGER (supabase-js / supabase_flutter).
export class Blad extends Error { constructor(status, code, message, details = null) { super(message); Object.assign(this, { status, code, details }); } }
const id = s => '"' + String(s).replace(/"/g, '""') + '"';
const OPS = { eq: "=", neq: "<>", gt: ">", gte: ">=", lt: "<", lte: "<=" };

/** Dzieli tekst po przecinkach najwyższego poziomu (nawiasy i cudzysłowy zachowane). */
export function podziel(s) {
  const out = []; let d = 0, q = false, b = "";
  for (let i = 0; i < s.length; i++) { const c = s[i];
    if (q) { b += c; if (c === "\\") b += s[++i] ?? ""; else if (c === '"') q = false; continue; }
    if (c === '"') { q = true; b += c; } else if (c === "(" || c === "{" || c === "[") { d++; b += c; } else if (c === ")" || c === "}" || c === "]") { d--; b += c; }
    else if (c === "," && !d) { out.push(b); b = ""; } else b += c; }
  if (b || out.length) out.push(b); return out;
}
const bezCudz = s => s.length > 1 && s[0] === '"' && s.at(-1) === '"' ? s.slice(1, -1).replace(/\\(.)/g, "$1") : s;

class Zapytanie {
  constructor(baza) { this.b = baza; this.p = []; this.n = 0; }
  par(v) { this.p.push(v); return "$" + this.p.length + "::text"; }
  kolumna(t, k) { const typ = this.b.tabele.get(t)?.get(k); if (!typ) throw new Blad(400, "42703", `Nieznana kolumna ${t}.${k}`); return typ; }
  /** Lista pól: „*”, kolumny i powiązane tabele, np. sk_profiles!klucz(full_name,email), sk_scans(count) */
  pola(t, a, sel, klucz) {
    const out = [];
    for (const raw of podziel(sel || "*")) { const s = raw.trim(); if (!s) continue;
      if (s === "*") { out.push(a + ".*"); continue; }
      const m = s.match(/^(?:([\w]+):)?([\w]+)(?:!([\w]+))?(?:!(?:inner|left))?\((.*)\)$/s);
      if (m) { const [, alias, rel, hint, wew] = m; if (!this.b.tabele.has(rel)) throw new Blad(400, "PGRST200", "Brak powiązania z " + rel);
        const pas = f => !hint || f.nazwa === hint || f.kz.includes(hint) || f.kd.includes(hint);
        const jeden = this.b.fk.filter(f => f.z === klucz && f.do === rel && pas(f)), wiele = this.b.fk.filter(f => f.do === klucz && f.z === rel && pas(f));
        const f = jeden[0] || wiele[0]; if (!f) throw new Blad(400, "PGRST200", `Brak powiązania ${klucz} – ${rel}`);
        if ((jeden.length || wiele.length) > 1) throw new Blad(300, "PGRST201", `Niejednoznaczne powiązanie ${klucz} – ${rel}`);
        const e = "e" + ++this.n, ile = wew.trim() === "count", pola = ile ? "count(*) as count" : this.pola(rel, e, wew, rel);
        const war = (jeden[0] ? f.kd.map((k, i) => `${e}.${id(k)} = ${a}.${id(f.kz[i])}`) : f.kz.map((k, i) => `${e}.${id(k)} = ${a}.${id(f.kd[i])}`)).join(" and ");
        const pod = `select ${pola} from public.${id(rel)} ${e} where ${war}`;
        out.push((jeden[0] ? `(select row_to_json(x) from (${pod}) x)` : `coalesce((select json_agg(x) from (${pod}) x), '[]'::json)`) + " as " + id(alias || rel)); continue; }
      const c = s.match(/^(?:([\w]+):)?([\w]+)$/); if (!c) throw new Blad(400, "PGRST100", "Nieobsługiwane pole: " + s);
      this.kolumna(klucz, c[2]); out.push(`${a}.${id(c[2])}` + (c[1] ? " as " + id(c[1]) : "")); }
    return out.join(", ");
  }
  warunek(t, a, k, w) {
    let nie = ""; if (w.startsWith("not.")) { nie = "not "; w = w.slice(4); }
    const i = w.indexOf("."), op = i < 0 ? w : w.slice(0, i), v = i < 0 ? "" : w.slice(i + 1), typ = this.kolumna(t, k), kol = `${a}.${id(k)}`;
    if (OPS[op]) return `${nie}(${kol} ${OPS[op]} ${this.par(v)}::${typ})`;
    if (op === "is") { const x = v.toLowerCase(); if (!["null", "true", "false", "unknown"].includes(x)) throw new Blad(400, "PGRST100", "Błędny warunek is"); return `(${kol} is ${nie}${x})`; }
    if (op === "in") { const l = podziel(v.replace(/^\(|\)$/g, "")).map(bezCudz); return l.length ? `${nie}(${kol} in (${l.map(x => `${this.par(x)}::${typ}`).join(",")}))` : nie ? "true" : "false"; }
    if (op === "like" || op === "ilike") return `${nie}(${kol}::text ${op} ${this.par(v.replace(/\*/g, "%"))})`;
    if (op === "cs" || op === "cd" || op === "ov") return `${nie}(${kol} ${{ cs: "@>", cd: "<@", ov: "&&" }[op]} ${this.par(v)}::${typ})`;
    throw new Blad(400, "PGRST100", "Nieobsługiwany warunek: " + op);
  }
  grupa(t, a, s, lacz) {
    return "(" + podziel(s.replace(/^\(|\)$/g, "")).map(x => { const g = x.match(/^(not\.)?(and|or)(\(.*\))$/s); if (g) return (g[1] ? "not " : "") + this.grupa(t, a, g[3], g[2]);
      const i = x.indexOf("."); return this.warunek(t, a, x.slice(0, i), x.slice(i + 1)); }).join(` ${lacz} `) + ")";
  }
  filtry(t, a, url) {
    const w = [];
    for (const [k, v] of url.searchParams) { if (["select", "order", "limit", "offset", "on_conflict", "columns", "apikey"].includes(k)) continue;
      if (k === "or" || k === "and") w.push(this.grupa(t, a, v, k)); else if (k === "not.or" || k === "not.and") w.push("not " + this.grupa(t, a, v, k.slice(4))); else w.push(this.warunek(t, a, k, v)); }
    return w;
  }
  kolejnosc(t, a, url) {
    const o = url.searchParams.get("order"); if (!o) return "";
    return " order by " + o.split(",").map(x => { const [k, ...r] = x.split("."); this.kolumna(t, k); return `${a}.${id(k)} ${r.includes("desc") ? "desc" : "asc"}${r.includes("nullsfirst") ? " nulls first" : r.includes("nullslast") ? " nulls last" : ""}`; }).join(", ");
  }
}
const liczba = (v, d, max) => { if (v == null) return d; const n = Number(v); if (!Number.isInteger(n) || n < 0) throw new Blad(400, "PGRST100", "Błędny limit"); return Math.min(n, max); };

const STATUS = { "42501": 403, "23505": 409, "23503": 409, "PGRST116": 406, "42P01": 404, "42883": 404 };
export function opisBledu(e, claims) {
  if (e instanceof Blad) return [e.status, { code: e.code, message: e.message, details: e.details, hint: null }];
  const code = e.code && /^[0-9A-Z]{5}$/.test(e.code) ? e.code : null;
  if (!code) return [500, { code: "XX000", message: "Błąd serwera RENGER", details: null, hint: null }];
  return [code === "42501" && !claims?.sub ? 401 : STATUS[code] || 400, { code, message: e.message, details: e.detail ?? null, hint: e.hint ?? null }];
}

export async function rest(baza, claims, req) {
  const { url, metoda, naglowki, tresc } = req, czesci = url.pathname.replace(/^\/rest\/v1\/?/, "").split("/").map(decodeURIComponent);
  if (czesci[0] === "rpc") return rpc(baza, claims, czesci[1], url, metoda, tresc);
  const t = czesci[0]; if (!t || czesci.length > 1 || !baza.tabele.has(t)) throw new Blad(404, "42P01", "Nie ma takiej tabeli: " + t);
  const prefer = String(naglowki.prefer || ""), jeden = String(naglowki.accept || "").includes("vnd.pgrst.object"), zwroc = metoda === "GET" || metoda === "HEAD" || prefer.includes("return=representation");
  const z = new Zapytanie(baza), zrodlo = `public.${id(t)}`, sel = url.searchParams.get("select") || "*";
  let cialo = null, status = 200;
  if (metoda === "POST" || metoda === "PATCH") { try { cialo = JSON.parse(tresc.toString("utf8") || "null"); } catch { throw new Blad(400, "PGRST102", "Nieprawidłowy JSON"); } if (!cialo || typeof cialo !== "object") throw new Blad(400, "PGRST102", "Puste dane"); }
  const kolumny = rows => { const k = [...new Set(rows.flatMap(r => Object.keys(r)))]; k.forEach(x => { if (!baza.tabele.get(t).has(x)) throw new Blad(400, "PGRST204", `Nie ma kolumny ${x} w ${t}`); }); return k; };
  let sql, licz = null;
  if (metoda === "GET" || metoda === "HEAD") {
    const w = z.filtry(t, "t", url), gdzie = w.length ? " where " + w.join(" and ") : "", ileP = z.p.length;
    if (prefer.includes("count=")) licz = { sql: `select count(*)::int n from ${zrodlo} t${gdzie}`, p: z.p.slice(0, ileP) };
    sql = `select ${z.pola(t, "t", sel, t)} from ${zrodlo} t${gdzie}${z.kolejnosc(t, "t", url)} limit ${liczba(url.searchParams.get("limit"), 1000, 1000)} offset ${liczba(url.searchParams.get("offset"), 0, 1e9)}`;
  } else if (metoda === "POST") {
    const rows = Array.isArray(cialo) ? cialo : [cialo], k = kolumny(rows); if (!rows.length) return { status: 201, tresc: zwroc ? "[]" : "" };
    let konflikt = "";
    if (prefer.includes("resolution=")) {
      const oc = (url.searchParams.get("on_conflict") || "").split(",").filter(Boolean).map(bezCudz); oc.forEach(x => z.kolumna(t, x));
      konflikt = ` on conflict ${oc.length ? "(" + oc.map(id).join(",") + ")" : ""} ` + (prefer.includes("ignore-duplicates") || !k.filter(x => !oc.includes(x)).length ? "do nothing" : "do update set " + k.filter(x => !oc.includes(x)).map(x => `${id(x)} = excluded.${id(x)}`).join(", "));
      if (!oc.length && konflikt.includes("do update")) throw new Blad(400, "PGRST100", "Podaj on_conflict");
    }
    sql = `insert into ${zrodlo} (${k.map(id).join(",")}) select ${k.map(x => "d." + id(x)).join(",")} from json_populate_recordset(null::${zrodlo}, ${z.par(JSON.stringify(rows))}::json) d${konflikt}`;
    if (!k.length) sql = `insert into ${zrodlo} default values`; status = 201;
  } else if (metoda === "PATCH") {
    const k = kolumny([cialo]); if (!k.length) throw new Blad(400, "PGRST102", "Puste dane"); const d = z.par(JSON.stringify(cialo)), w = z.filtry(t, "t", url);
    if (!w.length) throw new Blad(400, "21000", "Zmiana wymaga warunku");
    sql = `update ${zrodlo} t set ${k.map(x => `${id(x)} = d.${id(x)}`).join(", ")} from json_populate_record(null::${zrodlo}, ${d}::json) d where ${w.join(" and ")}`;
  } else if (metoda === "DELETE") {
    const w = z.filtry(t, "t", url); if (!w.length) throw new Blad(400, "21000", "Usuwanie wymaga warunku");
    sql = `delete from ${zrodlo} t where ${w.join(" and ")}`;
  } else throw new Blad(405, "PGRST117", "Nieobsługiwana metoda");
  const zapis = !["GET", "HEAD"].includes(metoda);
  if (zapis && zwroc) sql = `with z as (${sql} returning ${metoda === "POST" ? "*" : "t.*"}), y as (select ${z.pola(t, "z", sel, t)} from z)`;
  return baza.jako(claims, async tx => {
    if (zapis && !zwroc) { await tx.query(sql, z.p); return { status: metoda === "POST" ? 201 : 204, tresc: "" }; }
    const r = (await tx.query(zapis ? `${sql} select coalesce(json_agg(y),'[]')::text j, count(*)::int n from y` : `select coalesce(json_agg(y),'[]')::text j, count(*)::int n from (${sql}) y`, z.p)).rows[0];
    const h = {}; if (licz) { const n = (await tx.query(licz.sql, licz.p)).rows[0].n; h["Content-Range"] = (r.n ? `0-${r.n - 1}` : "*") + "/" + n; }
    if (jeden) { if (r.n !== 1) throw new Blad(406, "PGRST116", "JSON object requested, multiple (or no) rows returned", `The result contains ${r.n} rows`); return { status, tresc: r.j.replace(/^\[/, "").replace(/\]$/, ""), naglowki: h }; }
    return { status, tresc: metoda === "HEAD" ? "" : r.j, naglowki: h };
  });
}

async function rpc(baza, claims, nazwa, url, metoda, tresc) {
  if (metoda !== "POST") throw new Blad(405, "PGRST117", "Nieobsługiwana metoda");
  let a; try { a = JSON.parse(tresc.toString("utf8") || "{}") || {}; } catch { throw new Blad(400, "PGRST102", "Nieprawidłowy JSON"); }
  const dane = Object.keys(a), f = (baza.funkcje.get(nazwa) || []).find(x => dane.every(k => x.arg.some(y => y.nazwa === k)) && x.arg.every(y => y.domyslny || dane.includes(y.nazwa)));
  if (!f) throw new Blad(404, "PGRST202", `Nie ma funkcji ${nazwa}(${dane.join(", ")})`);
  if ([...url.searchParams.keys()].some(k => !["select", "apikey"].includes(k))) throw new Blad(400, "PGRST100", "Filtry funkcji nie są obsługiwane");
  const uz = f.arg.filter(x => dane.includes(x.nazwa)), wyw = `public.${id(nazwa)}(${uz.map(x => `${id(x.nazwa)} => x.${id(x.nazwa)}`).join(", ")})`;
  const z = uz.length ? `from json_to_record($1::text::json) as x(${uz.map(x => `${id(x.nazwa)} ${x.typ}`).join(", ")})` : "", p = uz.length ? [JSON.stringify(a)] : [];
  const sql = f.pusta ? `select ${wyw} ${z}` : f.zbior ? `select coalesce(json_agg(f),'[]')::text j ${z ? z + ", lateral" : "from"} ${wyw} f` : f.wiersz ? `select row_to_json(f)::text j ${z ? z + ", lateral" : "from"} ${wyw} f` : `select to_json(${wyw})::text j ${z}`;
  return baza.jako(claims, async tx => { const r = (await tx.query(sql, p)).rows[0]; return f.pusta ? { status: 204, tresc: "" } : { status: 200, tresc: r?.j ?? "null" }; });
}
