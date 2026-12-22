// Próba RENGER Ochrona na emulatorze z prawdziwym serwerem RENGER (serwer-windows/tests/start_dla_telefonu.sh na tym samym komputerze).
// Użycie: node emulator.mjs <proba.apk> <folder zrzutów>
import { _android } from "playwright"; import { execFileSync } from "node:child_process"; import https from "node:https"; import assert from "node:assert"; import fs from "node:fs";
const PK = "pl.sknexilis.renger_ochrona", Z = process.argv[3] || "zrzuty"; fs.mkdirSync(Z, { recursive: true });
const { kod } = JSON.parse(fs.readFileSync("/tmp/proba.json", "utf8"));
const adb = (...a) => execFileSync("adb", a, { encoding: "utf8", timeout: 120000 }).trim(), czekaj = ms => new Promise(r => setTimeout(r, ms)), ok = t => console.log("OK  " + t);
const ekran = n => fs.writeFileSync(`${Z}/${n}.png`, execFileSync("adb", ["exec-out", "screencap", "-p"], { maxBuffer: 5e7 }));
const w = (p, m = "GET", b, h = {}) => new Promise((dobrze, zle) => { const r = https.request({ host: "127.0.0.1", port: 47816, path: p, method: m, rejectUnauthorized: false, timeout: 20000, headers: h }, x => { const c = []; x.on("data", d => c.push(d)).on("end", () => dobrze({ s: x.statusCode, t: Buffer.concat(c).toString() })); }); r.on("error", zle).on("timeout", () => r.destroy(new Error("limit czasu"))); if (b) r.write(b); r.end(); });
// Ekrany Fluttera (wybór serwera) – przez dostępność Androida
const wezly = () => { try { adb("shell", "uiautomator", "dump", "/sdcard/u.xml"); } catch { return []; } return [...adb("shell", "cat", "/sdcard/u.xml").matchAll(/<node [^>]*>/g)].map(([n]) => { const a = k => (n.match(new RegExp(` ${k}="([^"]*)"`)) || [])[1] || "", [x1, y1, x2, y2] = (a("bounds").match(/\d+/g) || []).map(Number); return { t: (a("text") + " " + a("content-desc") + " " + a("hint")).trim(), k: a("class"), x: (x1 + x2) / 2 | 0, y: (y1 + y2) / 2 | 0 }; }); };
const znajdz = async (f, co, s = 60) => { let l = []; for (let i = 0; i < s; i++) { l = wezly(); const n = l.find(f); if (n) return n; const anr = l.find(x => /^(Wait|Czekaj)$/i.test(x.t)); if (anr) dotknij(anr); await czekaj(1000); } throw new Error("Nie ma na ekranie: " + co + "\nJest: " + l.map(x => x.t).filter(Boolean).join(" | ")); };
const dotknij = n => adb("shell", "input", "tap", String(n.x), String(n.y));
let strony = null;
const strona = async () => { strony = null; const [u] = await _android.devices(); u.setDefaultTimeout(60000); const v = await u.webView({ pkg: PK }), p = await v.page(); strony = p; const min = 60000;
  const czek = async (f, a, t = min) => { const k = Date.now() + t; for (;;) { let r; try { r = await p.evaluate(f, a); } catch (e) { if (Date.now() > k) throw e; } if (r) return r; if (Date.now() > k) throw new Error("Nie doczekano: " + f + " " + JSON.stringify(a ?? "")); await czekaj(300); } };
  const widac = (s, t) => czek(x => { const e = document.querySelector(x); return !!e && e.getClientRects().length > 0; }, s, t);
  return { czek, widac, tekst: s => p.evaluate(x => document.querySelector(x).innerText, s), licz: f => p.evaluate(f),
    klik: async s => { await widac(s); await p.evaluate(x => document.querySelector(x).click(), s); }, wpisz: async (s, v) => { await widac(s); await p.evaluate(([x, y]) => { const e = document.querySelector(x); e.value = y; e.dispatchEvent(new Event("input", { bubbles: true })); }, [s, v]); } }; };
const siec = on => { adb("shell", "svc", "wifi", on ? "enable" : "disable"); adb("shell", "svc", "data", on ? "enable" : "disable"); };
try {
  const { klucz } = JSON.parse((await w("/renger/info")).t), K = { apikey: klucz, "content-type": "application/json" };
  const zaloguj = async l => JSON.parse((await w("/auth/v1/token?grant_type=password", "POST", JSON.stringify({ email: l + "@renger.local", password: "Dobre-haslo-77" }), K)).t);
  const A = { ...K, authorization: "Bearer " + (await zaloguj("adam")).access_token }, O = { ...K, authorization: "Bearer " + (await zaloguj("ochrona1")).access_token };
  const baza = async (tabela, q) => JSON.parse((await w(`/rest/v1/${tabela}?${q}`, "GET", null, O)).t);
  const wBazie = async (tabela, q, s = 60) => { for (let i = 0; i < s; i++) { const r = await baza(tabela, q); if (r.length) return r; await czekaj(1000); } throw new Error("Nie ma w bazie: " + tabela + " " + q); };

  adb("install", "-r", "-g", process.argv[2]); adb("shell", "am", "start", "-W", "-n", PK + "/pl.sknexilis.renger_manager.MainActivity");
  await znajdz(x => /RENGER OCHRONA/.test(x.t), "nagłówek RENGER OCHRONA", 120); const pole = await znajdz(x => /EditText/.test(x.k), "pole adresu"); ekran("1_wybor_serwera"); ok("aplikacja startuje i prosi o serwer");
  dotknij(pole); await czekaj(1500); adb("shell", "input", "text", "10.0.2.2"); adb("shell", "input", "keyevent", "KEYCODE_ENTER");
  const zgoda = await znajdz(x => /Kod jest taki sam/.test(x.t), "porównanie kodu", 60); assert.ok(wezly().some(x => x.t.includes(kod)), "inny kod serwera niż " + kod); ekran("2_kod_serwera"); ok("telefon pokazuje kod serwera " + kod); dotknij(zgoda);

  let p = await strona(); await p.widac("#formLogin"); assert.equal(await p.tekst("#loginTitle"), "RENGER Ochrona"); await czekaj(1500); ekran("3_logowanie");
  const wejdz = async (l, h) => { await p.wpisz("#loginEmail", l); await p.wpisz("#loginPass", h); await p.klik("#formLogin button[type=submit]"); };
  await wejdz("ochrona1", "zle-haslo-11"); await p.czek(() => /Błędny login/.test(document.querySelector("#loginMsg").textContent)); ok("złe hasło odrzucone");
  await wejdz("patrol1", "Dobre-haslo-77"); await p.widac("#viewDenied"); assert.match(await p.tekst("#deniedText"), /nie ma dostępu/); ok("konto bez dostępu do Ochrony odrzucone"); await p.klik("#btnLogout"); await p.widac("#formLogin");
  await wejdz("ochrona1", "Dobre-haslo-77"); await p.widac("#viewApp"); await p.czek(() => /Olga/.test(document.querySelector("#hello").textContent)); await czekaj(3500); ekran("4_pulpit"); ok("ochrona zalogowana");
  const menu = await p.licz(() => [...document.querySelectorAll("#nav button[data-sec]")].filter(b => { const r = b.getBoundingClientRect(); return r.left >= 0 && r.right <= innerWidth + 1 && r.bottom <= innerHeight + 1; }).length), wszystkie = await p.licz(() => document.querySelectorAll("#nav button[data-sec]").length);
  assert.equal(menu, wszystkie); assert.ok(await p.licz(() => document.documentElement.scrollWidth <= innerWidth + 1 && document.querySelector("#btnLogout").getBoundingClientRect().right <= innerWidth)); ok(`całe menu widoczne (${menu} zakładek), nic nie wystaje`);

  // awizacja od Komendanta przychodzi na żywo
  await p.czek(() => rt?.state === "joined"); const tab = "RZ77" + String(Date.now()).slice(-3);
  const aw = await w("/rest/v1/sk_awizacje", "POST", JSON.stringify({ client_uuid: crypto.randomUUID(), kind: "dostawa", company: "Próba Żółć", plates: [tab], valid_from: new Date(Date.now() - 6e4).toISOString(), valid_to: new Date(Date.now() + 36e5).toISOString() }), A); assert.ok(aw.s < 300, aw.t);
  await p.czek(() => /Nowa awizacja: Próba Żółć/.test(document.querySelector("#toast").textContent)); ekran("5_nowa_awizacja"); ok("nowa awizacja pojawia się sama");
  await p.klik("#nav button[data-sec=gate]"); await p.wpisz("#plateInput", tab); await p.klik("#btnCheckPlate"); await p.czek(() => /POJAZD AWIZOWANY/.test(document.querySelector("#plateVerdict").textContent)); ekran("6_brama"); await p.klik("button[data-dec=wpuszczono]");
  assert.equal((await wBazie("sk_vehicle_movements", "plate=eq." + tab))[0].direction, "wjazd"); ok("wjazd zapisany na serwerze");
  await p.wpisz("#plateInput", "XX00000"); await p.klik("#btnCheckPlate"); await p.czek(() => /BRAK AWIZACJI/.test(document.querySelector("#plateVerdict").textContent)); ok("auto bez awizacji oznaczone");

  // wyjście z zasięgu Wi-Fi: wpis czeka w telefonie i wysyła się sam
  siec(false); await p.czek(() => /OFFLINE/.test(document.querySelector("#conn").textContent)); await p.wpisz("#plateInput", tab); await p.klik("#btnCheckPlate"); await p.czek(() => /BRAK POŁĄCZENIA/.test(document.querySelector("#plateVerdict").textContent));
  await p.klik("#nav button[data-sec=book]"); const wpis = "Obchód bez zasięgu " + Date.now(); await p.wpisz("#bkBody", wpis); await p.klik("#formBook button[type=submit]"); await p.czek(() => /1 w kolejce/.test(document.querySelector("#conn").textContent)); await czekaj(800); ekran("7_bez_zasiegu"); assert.equal((await baza("sk_duty_book", "body=eq." + encodeURIComponent(wpis))).length, 0); ok("bez zasięgu: wpis czeka w telefonie");
  siec(true); await wBazie("sk_duty_book", "body=eq." + encodeURIComponent(wpis), 90); await p.czek(() => !/kolejce|OFFLINE/.test(document.querySelector("#conn").textContent)); assert.equal((await baza("sk_duty_book", "body=eq." + encodeURIComponent(wpis))).length, 1); ok("po powrocie zasięgu wpis wysłany sam, jeden raz");

  // wpis z kolejki przeżywa zamknięcie aplikacji
  siec(false); await p.czek(() => /OFFLINE/.test(document.querySelector("#conn").textContent)); await p.wpisz("#bkBody", wpis + " B"); await p.klik("#formBook button[type=submit]"); await p.czek(() => /1 w kolejce/.test(document.querySelector("#conn").textContent)); await czekaj(6000);
  adb("shell", "am", "force-stop", PK); siec(true); await czekaj(12000); adb("shell", "am", "start", "-W", "-n", PK + "/pl.sknexilis.renger_manager.MainActivity"); p = await strona(); await p.widac("#viewApp"); await wBazie("sk_duty_book", "body=eq." + encodeURIComponent(wpis + " B"), 90); ok("po zamknięciu aplikacji: bez ponownego logowania, zaległy wpis wysłany");
  assert.match(adb("shell", "dumpsys", "window"), /KEEP_SCREEN_ON/); ok("ekran nie gaśnie przy otwartej Ochronie");
  adb("shell", "input", "keyevent", "KEYCODE_HOME"); await czekaj(3000); adb("shell", "am", "start", "-W", "-n", PK + "/pl.sknexilis.renger_manager.MainActivity"); p = await strona(); await p.widac("#viewApp"); ok("powrót do aplikacji");
  console.log("WSZYSTKO OK"); process.exit(0);
} catch (e) { console.error("BŁĄD", e.stack); try { ekran("blad"); } catch {} try { console.error("strona:", (await strony?.evaluate(() => document.body.innerText))?.slice(0, 1500)); } catch {} try { console.error(adb("logcat", "-d", "-t", "4000").split("\n").filter(x => /flutter|renger|AndroidRuntime|chromium/i.test(x)).slice(-50).join("\n")); } catch {} process.exit(1); }
