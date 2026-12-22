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
console.log("dist gotowe:", (fs.statSync(path.join(D, "silnik.cjs")).size / 1e6).toFixed(1), "MB");
