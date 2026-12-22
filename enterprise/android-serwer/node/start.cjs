// RENGER Serwer w telefonie: uruchamia ten sam silnik co program Windows (enterprise/serwer-windows).
"use strict";
const fs = require("fs"), path = require("path"), os = require("os"), crypto = require("crypto");
const [, , pliki, wersja] = process.argv, P = n => path.join(pliki, n), log = x => { try { fs.appendFileSync(P("serwer.log"), new Date().toISOString() + " " + String(x) + "\n"); } catch {} };
process.on("uncaughtException", e => log("Błąd: " + (e?.stack || e))); process.on("unhandledRejection", e => log("Błąd: " + (e?.stack || e)));
globalThis.crypto ??= crypto.webcrypto;
// Node w Androidzie nie ma danych językowych: normalize() nic nie robi, więc login „Łukasz Żak” zapisałby się inaczej niż na komputerze
if ("ą".normalize("NFD").length !== 2) { const u = require("./unorm.cjs"), f = { NFC: u.nfc, NFD: u.nfd, NFKC: u.nfkc, NFKD: u.nfkd }; Object.defineProperty(String.prototype, "normalize", { value: function (x = "NFC") { return f[x](String(this)); }, configurable: true, writable: true }); }
try { new TextDecoder("utf-8", { fatal: true }); } catch { const T = TextDecoder; globalThis.TextDecoder = class extends T { constructor(k, o = {}) { super(k, { ignoreBOM: !!o.ignoreBOM }); } }; }
globalThis.Intl ??= { DateTimeFormat: function () { return { resolvedOptions: () => ({ timeZone: "UTC", locale: "pl" }), format: d => new Date(d).toISOString() }; } };
// Android nie pozwala aplikacjom czytać listy kart sieciowych z Node – adresy podaje część Java
os.networkInterfaces = () => { try { return { wlan0: JSON.parse(fs.readFileSync(P("adresy.json"), "utf8")).map(address => ({ address, family: "IPv4", internal: false, netmask: "255.255.255.0" })) }; } catch { return {}; } };
const pisz = d => { fs.writeFileSync(P("serwer-dziala.json.tmp"), JSON.stringify(d), { mode: 0o600 }); fs.renameSync(P("serwer-dziala.json.tmp"), P("serwer-dziala.json")); };
const klucz = Buffer.from(process.env.RENGER_KLUCZ || "", "hex"); delete process.env.RENGER_KLUCZ;
const szyfr = {
  zamknij: t => { const iv = crypto.randomBytes(12), c = crypto.createCipheriv("aes-256-gcm", klucz, iv), d = Buffer.concat([c.update(t, "utf8"), c.final()]); return "a1:" + Buffer.concat([iv, c.getAuthTag(), d]).toString("base64"); },
  otworz: t => { const b = Buffer.from(t.slice(3), "base64"), c = crypto.createDecipheriv("aes-256-gcm", klucz, b.subarray(0, 12)); c.setAuthTag(b.subarray(12, 28)); return Buffer.concat([c.update(b.subarray(28)), c.final()]).toString("utf8"); } };
(async () => {
  try {
    if (klucz.length !== 32) throw new Error("Brak klucza sekretów");
    const { Silnik } = require("./silnik.cjs"), dir = P("RENGER-dane"), nowy = !fs.existsSync(path.join(dir, "serwer.json"));
    const s = new Silnik({ dir, zasoby: __dirname, szyfr, wersja, dziennik: log }); s.wczytaj = require;
    await s.start(nowy ? { tryb: "siec" } : {}); if (nowy) { s.ust.nazwa = "RENGER w telefonie"; s.zapiszUst(); }
    const zapisz = () => pisz({ port: s.portLokalny, klucz: s.sek.publiczny, nazwa: s.ust.nazwa, start: s.klucz || null }); zapisz(); let bylo = s.klucz, koniec = false;
    setInterval(async () => { if (s.klucz !== bylo) { bylo = s.klucz; zapisz(); }
      if (!koniec && fs.existsSync(P("stop"))) { koniec = true; try { await Promise.race([s.stop(), new Promise(r => setTimeout(r, 18000))]); } catch (e) { log(e.stack || e); } fs.rmSync(P("serwer-dziala.json"), { force: true }); fs.rmSync(P("stop"), { force: true }); process.exit(0); } }, 500);
  } catch (e) { log(e?.stack || e); pisz({ blad: "Serwer nie uruchomił się: " + (e?.message || e) }); setTimeout(() => process.exit(1), 300); }
})();
