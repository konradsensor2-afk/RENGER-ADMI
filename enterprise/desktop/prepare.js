// Kopiuje aplikacje web (Operacje, Administrator Studio) i lokalną bibliotekę supabase-js do katalogu app/.
// Dzięki temu programy Windows nie pobierają kodu z internetu przy starcie.
const fs = require("fs"), path = require("path");
const root = __dirname, web = path.join(root, "..", "manager-online"), out = path.join(root, "app");
fs.rmSync(out, { recursive: true, force: true });
for (const d of ["operacje", "admin-studio"]) {
  fs.mkdirSync(path.join(out, d), { recursive: true });
  for (const f of fs.readdirSync(path.join(web, d))) {
    if (f === "config.js") continue; // konfiguracji klienta nie pakujemy do instalatora
    fs.copyFileSync(path.join(web, d, f), path.join(out, d, f));
  }
}
fs.mkdirSync(path.join(out, "vendor"), { recursive: true });
fs.copyFileSync(require.resolve("@supabase/supabase-js/dist/umd/supabase.js"), path.join(out, "vendor", "supabase.js"));
console.log("app/ gotowe");
