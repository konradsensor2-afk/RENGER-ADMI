// RENGER w przeglądarce: ten sam silnik co w programie Windows (enterprise/serwer-windows), bez sieci i poczty.
import { Buffer } from "./zamienniki/bufor.mjs";
import { dysk } from "./zamienniki/fs.mjs";
import { zasoby } from "./zamienniki/pglite.mjs";
import { polaczGniazdo } from "./zamienniki/ws.mjs";
import { Silnik, Testowe } from "../serwer-windows/src/silnik.mjs";
import { totp } from "../serwer-windows/src/konta.mjs";
import schemat from "../serwer-windows/src/schemat.sql";
const URL_S = "http://127.0.0.1:47917", DIR = "/RENGER-dane";
class WPrzegladarce extends Silnik {
  async sluchaj() { this.baza_url = URL_S; this.portLokalny = 47917; this.odcisk = ""; this.kod = ""; }
  harmonogram() { setInterval(() => this.baza.q("select public.sk_run_command_jobs()").catch(() => {}), 300e3); }
}
// ---------- zapis w przeglądarce (IndexedDB); gdy niedostępny – dane żyją do zamknięcia karty ----------
const idb = f => new Promise((ok, zle) => { const o = indexedDB.open("renger-wersja-testowa", 1); o.onupgradeneeded = () => o.result.createObjectStore("stan"); o.onerror = () => zle(o.error); o.onsuccess = () => { const t = o.result.transaction("stan", "readwrite"), r = f(t.objectStore("stan")); t.oncomplete = () => { o.result.close(); ok(r.result); }; t.onerror = t.onabort = () => { o.result.close(); zle(t.error); }; }; });
const KLUCZ = "v1"; let s, termin, trwa = Promise.resolve(), koniec = false;
const zapisz = () => trwa = trwa.then(async () => { if (koniec) return; const baza = await s.baza.db.dumpDataDir("gzip"); await idb(x => x.put({ baza, dysk: [...dysk] }, KLUCZ)); }).catch(e => console.warn("Zapis w przeglądarce niedostępny:", e?.message));
const zmiana = () => { clearTimeout(termin); termin = setTimeout(zapisz, 2500); };
const TYLKO_ODCZYT = /\/rpc\/sk_(whoami|my_|crew_|grafik$|godziny|post_info|posts_view|server_info|check_plate|device_heartbeat)/;
export async function start(z, postep) {
  Object.assign(zasoby, z); let stan = null; try { stan = await idb(x => x.get(KLUCZ)); } catch {}
  if (stan?.baza) { zasoby.baza = stan.baza; for (const [k, v] of stan.dysk) dysk.set(k, v); }
  dysk.set("/zasoby/schemat.sql", new TextEncoder().encode(schemat)); postep("Uruchamiam bazę danych…");
  s = new WPrzegladarce({ dir: DIR, zasoby: "/zasoby", wersja: "1.6.2 HTML", dziennik: x => console.log("[silnik]", x), szyfr: { zamknij: t => Buffer.from(t).toString("base64"), otworz: t => Buffer.from(t, "base64").toString() } });
  s.wczytajFunkcje = () => ({});
  await s.start({ tryb: "komputer" });
  const wlasny = globalThis.fetch.bind(globalThis);   // funkcje serwera łączą się z „serwerem” w tej samej stronie
  globalThis.fetch = async (u, o) => { const a = String(u?.url || u); if (!a.startsWith(URL_S)) return wlasny(u, o); const q = new Request(u, o), w = await zapytaj(a, q.method, Object.fromEntries(q.headers), new Uint8Array(await q.arrayBuffer())); return new Response([204, 304].includes(w.status) ? null : w.tresc, { status: w.status, headers: w.naglowki }); };
  const env = { SUPABASE_URL: s.baza_url, SUPABASE_ANON_KEY: s.sek.publiczny, SUPABASE_SERVICE_ROLE_KEY: s.sek.serwis }; let f; globalThis.__Deno = { serve: x => { f = x; }, env: { get: k => env[k] } };
  await import("../supabase/functions/admin-konta/index.ts"); s.funkcje["admin-konta"] = f; await import("../supabase/functions/admin-mfa-reset/index.ts"); s.funkcje["admin-mfa-reset"] = f; await import("../supabase/functions/start-konfiguracji/index.ts"); s.funkcje["start-konfiguracji"] = f;
  postep("Przygotowuję konta testowe…"); if (await Testowe.daneTestowe(s)) await zapisz();
  return { url: s.baza_url, klucz: s.sek.publiczny, nazwa: "RENGER TEST" };
}
export async function zapytaj(adres, metoda, naglowki, tresc) {
  const u = new URL(adres); let status = 500, nag = {}; const cz = [];
  await new Promise((ok, zle) => { const r = { headersSent: false, writeHead(st, h) { status = st; nag = h || {}; r.headersSent = true; }, end(d) { if (d != null && d !== "") cz.push(typeof d === "string" ? new TextEncoder().encode(d) : new Uint8Array(d)); ok(); }, destroy: ok };
    const q = { url: u.pathname + u.search, method: metoda, headers: { ...naglowki, host: "127.0.0.1:47917" }, socket: { remoteAddress: "127.0.0.1" }, destroy() {}, async *[Symbol.asyncIterator]() { if (tresc?.length) yield Buffer.from(tresc); } };
    s.zadanie(q, r, true).catch(zle); });
  if (!["GET", "HEAD"].includes(metoda) && !TYLKO_ODCZYT.test(u.pathname)) zmiana();
  const h = {}; for (const [k, v] of Object.entries(nag)) if (/^content-(type|range|disposition)$/i.test(k)) h[k] = v; return { status, naglowki: h, tresc: cz[0] || new Uint8Array() };
}
export const gniazdo = klient => polaczGniazdo(s.nazywo, klient), kluczStartowy = () => s.klucz || null;
export const kod2fa = () => ({ kod: totp(s.sek.test2fa, Math.floor(Date.now() / 30000)), sekund: 30 - Math.floor(Date.now() / 1000) % 30 });
export async function odNowa() { koniec = true; clearTimeout(termin); await trwa; await idb(x => x.delete(KLUCZ)); location.reload(); }
