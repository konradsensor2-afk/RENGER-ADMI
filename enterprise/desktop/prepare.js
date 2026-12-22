// Kopiuje aplikacje web (Operacje, Administrator Studio) i lokalną bibliotekę supabase-js do katalogu app/.
// Dzięki temu programy Windows nie pobierają kodu z internetu przy starcie.
const fs = require("fs"), path = require("path");
const root = __dirname, web = path.join(root, "..", "manager-online"), out = path.join(root, "app");
fs.rmSync(out, { recursive: true, force: true });
for (const d of ["operacje", "admin-studio"]) {
  fs.mkdirSync(path.join(out, d), { recursive: true });
  for (const f of fs.readdirSync(path.join(web, d))) {
    // RC 1.4: config.js zawiera tylko adres i klucz PUBLICZNY logowania – pakujemy, aby nikt nie musiał ich wpisywać
    fs.copyFileSync(path.join(web, d, f), path.join(out, d, f));
  }
}
fs.mkdirSync(path.join(out, "vendor"), { recursive: true });
fs.copyFileSync(require.resolve("@supabase/supabase-js/dist/umd/supabase.js"), path.join(out, "vendor", "supabase.js"));
// RC 1.6: serwer dla Windows (enterprise/serwer-windows) – najpierw budujemy, potem kopiujemy wynik
require("child_process").execFileSync(process.execPath, ["build.mjs"], { cwd: path.join(root, "..", "serwer-windows"), stdio: "inherit" });
fs.rmSync(path.join(root, "silnik"), { recursive: true, force: true });
fs.cpSync(path.join(root, "..", "serwer-windows", "dist"), path.join(root, "silnik"), { recursive: true });
console.log("app/ i silnik/ gotowe");
