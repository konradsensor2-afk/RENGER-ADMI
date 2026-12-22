// Kopie bazy: na dysku (co godzinę, gdy coś się zmieniło; dzienne 30 dni) i zaszyfrowane na pocztę. Zdjęcia kopiowane osobno do folderu kopii.
import fs from "node:fs";
import path from "node:path";
import { createCipheriv, createDecipheriv, randomBytes, scryptSync } from "node:crypto";
const MAG = Buffer.from("RENGERK1");
const klucz = (h, s) => scryptSync(String(h).normalize("NFC"), s, 32, { N: 32768, r: 8, p: 1, maxmem: 128 * 1024 * 1024 });
export function zaszyfruj(dane, haslo) { const s = randomBytes(16), iv = randomBytes(12), c = createCipheriv("aes-256-gcm", klucz(haslo, s), iv); const x = Buffer.concat([c.update(dane), c.final()]); return Buffer.concat([MAG, s, iv, c.getAuthTag(), x]); }
export const zaszyfrowana = b => b.subarray(0, 8).equals(MAG);
export function odszyfruj(b, haslo) { try { const d = createDecipheriv("aes-256-gcm", klucz(haslo, b.subarray(8, 24)), b.subarray(24, 36)); d.setAuthTag(b.subarray(36, 52)); return Buffer.concat([d.update(b.subarray(52)), d.final()]); } catch { throw new Error("Hasło do kopii jest nieprawidłowe albo plik jest uszkodzony"); } }
export const znak = (d = new Date()) => { const p = n => String(n).padStart(2, "0"); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}_${p(d.getHours())}${p(d.getMinutes())}${p(d.getSeconds())}`; };
export async function zrzut(baza) { return Buffer.from(await (await baza.db.dumpDataDir("gzip")).arrayBuffer()); }
export function zapisz(folder, dane, kiedy = new Date()) {
  fs.mkdirSync(folder, { recursive: true }); const cel = path.join(folder, `renger-${znak(kiedy)}.tar.gz`), tmp = cel + ".tmp";
  const f = fs.openSync(tmp, "w"); try { fs.writeSync(f, dane); fs.fsyncSync(f); } finally { fs.closeSync(f); } fs.renameSync(tmp, cel);
  // 24 ostatnie + jedna na dzień z 30 dni
  const l = lista(folder), dni = new Set(), stare = Date.now() - 30 * 864e5;
  l.forEach((x, i) => { const d = x.nazwa.slice(7, 17), nowy = !dni.has(d) && x.czas > stare; dni.add(d); if (i >= 24 && !nowy) fs.rmSync(path.join(folder, x.nazwa), { force: true }); });
  return cel;
}
export function lista(folder) { try { return fs.readdirSync(folder).filter(n => /^renger-\d{4}-\d\d-\d\d_\d{6}\.tar\.gz$/.test(n)).map(nazwa => { const s = fs.statSync(path.join(folder, nazwa)); return { nazwa, czas: s.mtimeMs, rozmiar: s.size }; }).sort((a, b) => b.nazwa.localeCompare(a.nazwa)); } catch { return []; } }
/** Dokłada brakujące pliki (nazwy to identyfikatory, treść zmienia się tylko przy nadpisaniu – wtedy nowszy czas). */
export function lustro(z, na) { let n = 0; if (!fs.existsSync(z)) return 0;
  for (const d of fs.readdirSync(z)) { if (d.length !== 2) continue; fs.mkdirSync(path.join(na, d), { recursive: true });
    for (const f of fs.readdirSync(path.join(z, d))) { const a = path.join(z, d, f), b = path.join(na, d, f); if (!fs.existsSync(b) || fs.statSync(b).mtimeMs < fs.statSync(a).mtimeMs) { fs.copyFileSync(a, b); n++; } } } return n; }
