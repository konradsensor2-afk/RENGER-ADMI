// Dokłada CCTVG Upgradera do instalatora. Ten sam układ co w panelu CCTVG Studio (assets/cctvg-upgrader-admin.js):
// Upgrader + instalator + opis JSON + stopka 44 bajty. Gotowej paczki nie wolno już podpisywać – stopka musi być na końcu pliku.
// Użycie: node dolacz_upgrader.js <instalator.exe> <wynik.exe> <kod> <nazwa> <wersja>
const fs = require("fs"), path = require("path"), { createHash } = require("crypto");
const ZNAK = "CCTVG-UPGRADER-PACZKA-1!", [, , wej, wyj, kod, nazwa, wersja] = process.argv;
if (!wersja) { console.error("Użycie: node dolacz_upgrader.js <instalator.exe> <wynik.exe> <kod> <nazwa> <wersja>"); process.exit(2); }
const u = fs.readFileSync(path.join(__dirname, "upgrader", "CCTVG-Upgrader-Setup.exe")), t = fs.readFileSync(wej);
if (u.toString("latin1", 0, 2) !== "MZ" || t.toString("latin1", 0, 2) !== "MZ") throw new Error("To nie są pliki .exe");
if (t.toString("latin1", t.length - 24) === ZNAK) throw new Error("Ten instalator ma już Upgradera");
const o = Buffer.from(JSON.stringify({ kod, nazwa, wersja, typ: "nsis", plik: path.basename(wej).replace(/[^a-zA-Z0-9._-]/g, "-"), sha256: createHash("sha256").update(t).digest("hex") }));
const s = Buffer.alloc(44); s.writeBigInt64LE(BigInt(u.length), 0); s.writeBigInt64LE(BigInt(t.length), 8); s.writeInt32LE(o.length, 16); s.write(ZNAK, 20, "latin1");
fs.writeFileSync(wyj, Buffer.concat([u, t, o, s])); console.log("Paczka z Upgraderem:", wyj, (fs.statSync(wyj).size / 1048576).toFixed(1), "MB");
