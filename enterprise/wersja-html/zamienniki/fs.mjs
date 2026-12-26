// Pliki w pamięci (zdjęcia, ustawienia). Całość zapisuje się razem z bazą w przeglądarce.
import { Buffer } from "./bufor.mjs";
export const dysk = new Map(), n = p => String(p).replace(/\/+/g, "/").replace(/(.)\/$/, "$1"), brak = p => { throw Object.assign(new Error("Brak pliku " + p), { code: "ENOENT" }); };
const pod = p => [...dysk.keys()].filter(k => k.startsWith(n(p) + "/"));
export const existsSync = p => dysk.has(n(p)) || pod(p).length > 0, mkdirSync = () => {}, accessSync = () => {}, rmdirSync = () => {}, constants = {};
export const readFileSync = (p, k) => { const d = dysk.get(n(p)); if (!d) brak(p); return k ? Buffer.from(d).toString(k) : Buffer.from(d); };
export const writeFileSync = (p, d) => { dysk.set(n(p), typeof d === "string" ? new TextEncoder().encode(d) : new Uint8Array(d)); };
export const renameSync = (a, z) => { a = n(a); z = n(z); if (dysk.has(a)) { dysk.set(z, dysk.get(a)); dysk.delete(a); } else for (const k of pod(a)) { dysk.set(z + k.slice(a.length), dysk.get(k)); dysk.delete(k); } };
export const rmSync = p => { dysk.delete(n(p)); for (const k of pod(p)) dysk.delete(k); };
export const readdirSync = p => [...new Set(pod(p).map(k => k.slice(n(p).length + 1).split("/")[0]))];
export const statSync = p => ({ size: (dysk.get(n(p)) || brak(p)).length, mtimeMs: Date.now(), isDirectory: () => false }), statfsSync = () => ({ bavail: 1, bsize: 0 });
export const copyFileSync = (a, z) => dysk.set(n(z), dysk.get(n(a)));
export const openSync = p => { writeFileSync(p, ""); return p; }, writeSync = (p, d) => writeFileSync(p, d), fsyncSync = () => {}, closeSync = () => {};
export const createReadStream = p => ({ on() { return this; }, pipe(r) { r.end(readFileSync(p)); return r; } });
export const promises = { writeFile: async (p, d) => writeFileSync(p, d), rename: async (a, z) => renameSync(a, z), rm: async p => rmSync(p), readFile: async p => readFileSync(p) };
export default { existsSync, mkdirSync, accessSync, rmdirSync, constants, readFileSync, writeFileSync, renameSync, rmSync, readdirSync, statSync, statfsSync, copyFileSync, openSync, writeSync, fsyncSync, closeSync, createReadStream, promises };
