// Gotowa, pusta baza w programie. Tworzenie bazy od zera potrzebuje dwa razy więcej pamięci niż praca i w 32-bitowym Windows się nie udawało.
import fs from "node:fs";
import path from "node:path";
import { gunzipSync } from "node:zlib";
/** Rozpakowuje archiwum obok i dopiero gotowy folder ustawia na miejsce (przerwanie nie zostawia połowy bazy). */
export function rozpakuj(plik, cel) {
  const b = gunzipSync(fs.readFileSync(plik)), tmp = cel + ".nowa", tekst = (o, n) => { const s = b.subarray(o, o + n), k = s.indexOf(0); return s.subarray(0, k < 0 ? n : k).toString("utf8"); };
  fs.rmSync(tmp, { recursive: true, force: true }); fs.mkdirSync(tmp, { recursive: true });
  for (let o = 0; o + 512 <= b.length && b[o]; ) {
    const pre = tekst(o + 345, 155), nazwa = (pre ? pre + "/" : "") + tekst(o, 100), ile = parseInt(tekst(o + 124, 12).trim() || "0", 8), typ = String.fromCharCode(b[o + 156] || 48), p = path.join(tmp, nazwa);
    if (p !== tmp && !p.startsWith(tmp + path.sep)) throw new Error("Nieprawidłowa ścieżka w archiwum");
    if (typ === "5") fs.mkdirSync(p, { recursive: true }); else if (typ === "0") { fs.mkdirSync(path.dirname(p), { recursive: true }); fs.writeFileSync(p, b.subarray(o + 512, o + 512 + ile)); } else throw new Error("Nieznany wpis w archiwum: " + typ);
    o += 512 + Math.ceil(ile / 512) * 512;
  }
  if (!fs.existsSync(path.join(tmp, "PG_VERSION"))) throw new Error("Niepełne archiwum bazy"); fs.renameSync(tmp, cel);
}
