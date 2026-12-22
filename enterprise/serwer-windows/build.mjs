// Buduje dist/: silnik.cjs, funkcje/*.cjs, migracje/*.sql, schemat.sql. PGlite zostaje osobnym modułem (pliki wasm).
import { build } from "esbuild";
import fs from "node:fs";
import path from "node:path";
const K = import.meta.dirname, F = path.join(K, "../supabase/functions"), M = path.join(K, "../supabase/migrations"), D = path.join(K, "dist");
fs.rmSync(D, { recursive: true, force: true }); fs.mkdirSync(path.join(D, "migracje"), { recursive: true }); fs.mkdirSync(path.join(D, "funkcje"));
const npm = { name: "npm", setup(b) { b.onResolve({ filter: /^npm:/ }, a => b.resolve(a.path.slice(4).replace(/^(@[^/]+\/[^@/]+|[^@/]+)@[^/]+/, "$1"), { resolveDir: K, kind: a.kind })); } };
const wsp = { bundle: true, platform: "node", target: "node20", format: "cjs", plugins: [npm], logLevel: "warning", legalComments: "none", define: { "import.meta.url": "undefined" }, nodePaths: [path.join(K, "node_modules")] };
await build({ ...wsp, entryPoints: [path.join(K, "src/silnik.mjs")], outfile: path.join(D, "silnik.cjs"), external: ["@electric-sql/pglite", "@electric-sql/pglite/*"], banner: { js: "const Deno = { env: { get: () => undefined } };" } });
for (const f of ["admin-konta", "admin-mfa-reset", "start-konfiguracji"]) await build({ ...wsp, entryPoints: [path.join(F, f, "index.ts")], outfile: path.join(D, "funkcje", f + ".cjs"), banner: { js: `const Deno = globalThis.__rengerDeno(${JSON.stringify(f)});` } });
for (const m of fs.readdirSync(M).filter(x => x.endsWith(".sql"))) fs.copyFileSync(path.join(M, m), path.join(D, "migracje", m));
fs.copyFileSync(path.join(K, "src/schemat.sql"), path.join(D, "schemat.sql"));
// Gotowa, pusta baza ze wszystkimi migracjami (bez kont, kluczy i danych) – patrz src/pusta.mjs
{ const { createRequire } = await import("node:module"), os = await import("node:os"), { Baza, Kopie } = createRequire(import.meta.url)(path.join(D, "silnik.cjs")), t = fs.mkdtempSync(path.join(os.tmpdir(), "renger-pusta-"));
  const mg = path.join(D, "migracje"), b = await Baza.otworz({ dir: path.join(t, "baza"), schemat: fs.readFileSync(path.join(D, "schemat.sql"), "utf8"), migracje: fs.readdirSync(mg).sort().map(nazwa => ({ nazwa, sql: fs.readFileSync(path.join(mg, nazwa), "utf8") })) });
  const { n } = (await b.q("select (select count(*) from auth.users) + (select count(*) from public.sk_profiles) + (select count(*) from public.sk_setup_keys) as n"))[0]; if (Number(n)) throw new Error("Pusta baza zawiera konta albo klucze");
  await b.db.exec("checkpoint"); fs.writeFileSync(path.join(D, "pusta.tar.gz"), await Kopie.zrzut(b)); await b.zamknij(); fs.rmSync(t, { recursive: true, force: true }); }
console.log("dist gotowe:", (fs.statSync(path.join(D, "silnik.cjs")).size / 1e6).toFixed(1), "MB");
