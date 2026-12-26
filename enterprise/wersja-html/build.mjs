// Składa jeden plik HTML: silnik + baza (PGlite) + ekrany Managera, Ochrony, Konfiguracji i symulator telefonu. Wynik: dist/RENGER_WERSJA_TESTOWA.html
import { build } from "../serwer-windows/node_modules/esbuild/lib/main.js"; import fs from "node:fs"; import path from "node:path"; import { gzipSync } from "node:zlib";
const K = import.meta.dirname, SW = path.join(K, "../serwer-windows"), PG = path.join(SW, "node_modules/@electric-sql/pglite/dist"), MO = path.join(K, "../manager-online"), czyt = (...p) => fs.readFileSync(path.join(...p), "utf8");
if (!fs.existsSync(path.join(SW, "dist/pusta.tar.gz"))) throw new Error("Najpierw zbuduj silnik: cd ../serwer-windows && node build.mjs");
const Z = n => path.join(K, "zamienniki", n), mapa = { crypto: "crypto.mjs", fs: "fs.mjs", ws: "ws.mjs", util: "puste.mjs", http: "puste.mjs", https: "puste.mjs", zlib: "puste.mjs", os: "puste.mjs", dgram: "puste.mjs", "fs/promises": "puste.mjs", url: "puste.mjs", module: "puste.mjs" };
const zam = { name: "zamienniki", setup(b) {
  b.onResolve({ filter: /^(node:)?[a-z/]+$/ }, a => { const n = a.path.replace("node:", ""); if (n === "path") return { path: path.join(K, "node_modules/path-browserify/index.js") }; if (mapa[n]) return { path: Z(mapa[n]) }; });
  b.onResolve({ filter: /^@electric-sql\/pglite(\/contrib\/pgcrypto)?$/ }, () => ({ path: Z("pglite.mjs") })); b.onResolve({ filter: /\/(siec|poczta)\.mjs$/ }, () => ({ path: Z("puste.mjs") }));
  b.onResolve({ filter: /^npm:/ }, a => b.resolve(a.path.slice(4).replace(/^(@[^/]+\/[^@/]+|[^@/]+)@[^/]+/, "$1"), { resolveDir: SW, kind: a.kind })); } };
const w = await build({ entryPoints: [path.join(K, "silnik.mjs")], bundle: true, write: false, format: "iife", globalName: "RengerSilnik", platform: "browser", target: "es2022", minify: true, legalComments: "none", plugins: [zam], loader: { ".sql": "text" }, inject: [Z("bufor.mjs")],
  define: { Deno: "globalThis.__Deno", "import.meta.url": '"http://renger/"', "process.env.NODE_ENV": '"production"' }, nodePaths: [path.join(SW, "node_modules"), path.join(K, "node_modules")], logLevel: "warning" });
const skrypt = t => "<script>" + t.replace(/<\/script/gi, "<\\/script") + "</script>";
function okno(d, dodatki = "") { let h = czyt(MO, d, "index.html"); const wstaw = { "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2": null };
  h = h.replace(/<script src="([^"]+)"><\/script>/g, (_, s) => s in wstaw ? "<!--OKNO-->" : skrypt(czyt(MO, d, s))); if (h.split("<!--OKNO-->").length !== 2) throw new Error("Brak miejsca na bibliotekę w " + d);
  if (d === "operacje") { const a = "new URLSearchParams(location.search)"; if (h.split(a).length !== 2) throw new Error("Zmienił się odczyt programu"); h = h.replace(a, "new URLSearchParams(window.RENGER_ZAPYTANIE)"); }
  h = h.replace(/SK NEXILIS( POLAND)?/gi, "TWOJA FIRMA");   // plik jest publiczny – bez nazwy klienta na ekranach
  return h.replace("</head>", () => "<style>#btnZmienSerwer{display:none!important}" + dodatki + "</style></head>"); }
const tel = czyt(K, "telefon.html").replace("<script>\nconst $", () => "<!--OKNO-->" + skrypt(czyt(MO, "admin-studio/polacz.js")) + "<script>\nconst $"); if (!tel.includes("<!--OKNO-->")) throw new Error("telefon.html");
const op = okno("operacje"), D = { manager: op, ochrona: op, serwer: okno("admin-studio"), telefon: tel, okno: czyt(K, "okno.js").replace(/<\/script/gi, "<\\/script"), supabase: czyt(SW, "node_modules/@supabase/supabase-js/dist/umd/supabase.js").replace(/if\(!(\w+)\)throw new Error\("Automatic publicPath is not supported in this browser"\);/, "$1||='http://renger/';").replace(/<\/script/gi, "<\\/script") };
const b64 = (id, b) => `<script type="text/plain" id="${id}">${b.toString("base64")}</script>\n`, gz = f => gzipSync(fs.readFileSync(path.join(PG, f)), { level: 9 });
const dane = `<script type="application/json" id="d-okna">${JSON.stringify(D).replace(/</g, "\\u003c")}</script>\n` + b64("d-wasm", gz("pglite.wasm")) + b64("d-initdb", gz("initdb.wasm")) + b64("d-data", gz("pglite.data")) + b64("d-pgcrypto", fs.readFileSync(path.join(PG, "pgcrypto.tar.gz"))) + b64("d-baza", fs.readFileSync(path.join(SW, "dist/pusta.tar.gz")));
const html = czyt(K, "powloka.html").replace("/*DANE*/", () => dane).replace("/*SILNIK*/", () => w.outputFiles[0].text.replace(/<\/script/gi, "<\\/script").replace(/<!--/g, "<\\!--"));
fs.mkdirSync(path.join(K, "dist"), { recursive: true }); const cel = path.join(K, "dist/RENGER_WERSJA_TESTOWA.html"); fs.writeFileSync(cel, html); console.log(cel, (html.length / 1048576).toFixed(1), "MB");
