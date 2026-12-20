// Test dymny programu Electron (Linux, ten sam main.js co w Windows). Sieć zablokowana proxy → supabase-js musi być lokalny.
const { _electron: electron } = require("playwright");
const path = process.argv[2];
(async () => {
  const fs = require("fs"); const pkg = JSON.parse(fs.readFileSync(path + "/package.json"));
  for (const appKey of ["ochrona", "manager", "studio", "serwer"]) {
    pkg.rengerApp = appKey; fs.writeFileSync(path + "/package.json", JSON.stringify(pkg, null, 2));
    const app = await electron.launch({ executablePath: path + "/node_modules/electron/dist/electron", args: [path, "--proxy-server=127.0.0.1:9", "--no-sandbox"] });
    const win = await app.firstWindow(); await win.waitForTimeout(2500);
    const res = await win.evaluate(() => ({ supabase: typeof window.supabase?.createClient, title: document.title, hash: location.hash,
      visible: [...document.querySelectorAll("section")].filter(s => !s.classList.contains("hidden")).map(s => s.id) }));
    console.log(appKey, JSON.stringify(res), "okno:", await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows()[0].getTitle()));
    await win.screenshot({ path: `${process.env.SMOKE_OUT || "/tmp"}/smoke_${appKey}.png` });
    await app.close();
  }
  pkg.rengerApp = "manager"; fs.writeFileSync(path + "/package.json", JSON.stringify(pkg, null, 2) + "\n");
})().catch(e => { console.error(e); process.exit(1); });
