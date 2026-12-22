// Manager na telefonie (1080×2400): prawdziwy serwer RENGER, ekrany z APK, przeglądarka w rozmiarze telefonu.
// Naśladuje most.dart (pliki aplikacji + przekazywanie na serwer). Użycie: node tests/ekran_telefon.mjs <katalog zrzutów>
import fs from "node:fs"; import os from "node:os"; import path from "node:path"; import http from "node:http"; import net from "node:net"; import { createRequire } from "node:module";
import { createClient } from "@supabase/supabase-js"; import { WebSocket } from "ws"; globalThis.WebSocket ??= WebSocket;
const req = createRequire(import.meta.url), { Silnik } = req("../dist/silnik.cjs"), { chromium } = createRequire("/opt/npm-tools/node_modules/")("playwright");
const out = process.argv[2] || "/tmp/tel"; fs.mkdirSync(out, { recursive: true });
const www = path.join(import.meta.dirname, "../../android-manager/assets/www"), dir = fs.mkdtempSync(path.join(os.tmpdir(), "renger-tel-"));
const s = new Silnik({ dir, zasoby: path.join(import.meta.dirname, "../dist"), szyfr: { zamknij: t => Buffer.from(t).toString("base64"), otworz: t => Buffer.from(t, "base64").toString() }, wersja: "test", dziennik: () => {}, porty: { lokalny: 0, siec: 0, udp: 0 } });
s.wczytaj = req; await s.start(); const cel = new URL(s.baza_url), klucz = s.sek.publiczny;
const c = createClient(s.baza_url, klucz, { auth: { persistSession: false } });
for (const [email, role, full_name] of [["adam@renger.local", "komendant", "Adam Testowy"], ["jan@renger.local", "ochrona", "Jan Kowalski"]]) { const r = await c.functions.invoke("start-konfiguracji", { body: { key: s.klucz, action: "add", email, role, full_name, password: "Dobre-haslo-77", apps: [] } }); if (r.error) throw r.error; }
const srv = http.createServer((q, r) => { const p = q.url.split("?")[0], a = `http://127.0.0.1:${srv.address().port}`;
  if (/^\/(auth|rest|storage|functions)\/v1\//.test(p)) { const h = { ...q.headers }; delete h.host; delete h.origin; delete h.referer; const o = http.request({ host: cel.hostname, port: cel.port, path: q.url, method: q.method, headers: h }, x => { r.writeHead(x.statusCode, x.headers); x.pipe(r); }); o.on("error", () => { r.writeHead(502); r.end(); }); return q.pipe(o); }
  if (p === "/admin-studio/config.js") { r.setHeader("content-type", "text/javascript"); return r.end(`window.RengerTelefon={otworz:(u,n)=>{(window._tel??=[]).push(["otworz",u,n])},zapisz:(n,t)=>{(window._tel??=[]).push(["zapisz",n,t])},serwer:()=>{(window._tel??=[]).push(["serwer"])}};window.RENGER_CONFIG=${JSON.stringify({ supabaseUrl: a, supabasePublishableKey: klucz, serwer: { rodzaj: "telefon", nazwa: "Zakład (test)", url: a } })};`); }
  try { r.setHeader("content-type", p.endsWith(".js") ? "text/javascript" : "text/html; charset=utf-8"); r.end(fs.readFileSync(path.join(www, path.normalize(p)))); } catch { r.writeHead(404); r.end(); } });
srv.on("upgrade", (q, g, head) => { const d = net.connect(cel.port, cel.hostname, () => { d.write(`GET ${q.url} HTTP/1.1\r\n` + Object.entries(q.headers).filter(([k]) => k !== "origin").map(([k, v]) => `${k}: ${k === "host" ? cel.host : v}`).join("\r\n") + "\r\n\r\n"); d.write(head); d.pipe(g); g.pipe(d); }); d.on("error", () => g.destroy()); g.on("error", () => d.destroy()); });
await new Promise(r => srv.listen(0, "127.0.0.1", r));
const b = await chromium.launch(), k = await b.newContext({ viewport: { width: 412, height: 915 }, deviceScaleFactor: 2.62, isMobile: true, hasTouch: true, locale: "pl-PL" }), pg = await k.newPage();
const bledy = []; pg.on("pageerror", e => bledy.push(e.message)); pg.on("dialog", d => d.accept());
let zle = 0; const ok = (t, w) => { console.log((w ? "OK   " : "BŁĄD ") + t); if (!w) zle++; }, zrzut = n => pg.screenshot({ path: path.join(out, n + ".png") });
const szer = async n => { const w = await pg.evaluate(() => document.documentElement.scrollWidth); ok(`${n}: mieści się na szerokość (${w})`, w <= 412); };
try {
  await pg.goto(`http://127.0.0.1:${srv.address().port}/operacje/index.html?app=manager`); await pg.waitForTimeout(800); await zrzut("01_logowanie"); await szer("logowanie");
  ok("nazwa serwera i przycisk zmiany", (await pg.innerText("#loginSerwerNazwa")).includes("Zakład (test)"));
  await pg.fill("#loginEmail", "adam"); await pg.fill("#loginPass", "Dobre-haslo-77"); await pg.click("#formLogin button[type=submit]"); await pg.waitForSelector("#viewApp:not(.hidden)", { timeout: 15000 }); await zrzut("02_powitanie"); ok("wita Adama", (await pg.innerText("body")).includes("Witaj, Adam!")); await pg.waitForTimeout(3500); await zrzut("03_pulpit"); await szer("pulpit");
  const sekcje = await pg.$$eval("nav.side button:not(.hidden)", x => x.filter(e => e.offsetParent).map(e => e.textContent.trim())); console.log(sekcje.join(" | "));
  for (const [i, n] of sekcje.entries()) { await pg.locator("nav.side button:visible").nth(i).tap(); await pg.waitForTimeout(700); await szer(n); await pg.screenshot({ path: path.join(out, `s${String(i).padStart(2, "0")}.png`) }); }
  ok("bez błędów na stronie: " + bledy.join("; "), !bledy.length);
} catch (e) { ok(e.message, false); await zrzut("blad"); }
await b.close(); srv.close(); srv.closeAllConnections(); await s.stop(); fs.rmSync(dir, { recursive: true, force: true }); console.log("dowód: " + out); process.exit(zle ? 1 : 0);
