// SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG – program Windows (Electron)
// Bez telemetrii, bez zdalnej blokady, bez ukrytego dostępu. Kod: SK Nexilis (licencja Enterprise Lifetime).
const { app, BrowserWindow, shell, protocol, net, Menu, ipcMain } = require("electron");
const fs = require("fs");
const path = require("path");
const { pathToFileURL } = require("url");
const pkg = require("./package.json");

const APPS = {
  ochrona: { entry: "operacje/index.html",     title: "RENGER OCHRONA · SK NEXILIS POLAND" },
  manager: { entry: "operacje/index.html",     title: "RENGER MANAGER · SK NEXILIS POLAND" },
  studio:  { entry: "admin-studio/index.html", title: "RENGER ADMINISTRATOR STUDIO · SK NEXILIS POLAND" },
  // RC 1.3: osobny program do konfiguracji infrastruktury – otwiera Studio w zakładce SERVER CONFIGURATION
  serwer:  { entry: "admin-studio/index.html", hash: "konta", title: "RENGER SERVER CONFIGURATION · SK NEXILIS POLAND" }
};
APPS.konfigurator = APPS.serwer; // zgodność z instalacjami RC 1.2
// RC 1.3: jeden instalator „RENGER” – wspólny silnik, program wybierany parametrem skrótu --app=manager|ochrona|studio|serwer
const argApp = (process.argv.find(a => a.startsWith("--app=")) || "").slice(6);
const appKey = APPS[argApp] ? argApp : (APPS[pkg.rengerApp] ? pkg.rengerApp : "manager");
const cfg = APPS[appKey];
// osobne dane i blokada pojedynczego uruchomienia dla każdego programu
app.setPath("userData", path.join(app.getPath("appData"), "RENGER", appKey));
app.setAppUserModelId("pl.sknexilis.renger." + appKey);
const SUPABASE_CDN = "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2";
const LOCAL_SUPABASE = pathToFileURL(path.join(__dirname, "app", "vendor", "supabase.js")).toString();

if (!app.requestSingleInstanceLock()) app.quit();

// Klucz startowy (pierwsza konfiguracja bez hasła): plik kopiowany przez instalator do folderu programu
const KLUCZ = path.join(app.isPackaged ? path.dirname(process.execPath) : __dirname, "klucz_startowy.json");
const swoj = e => appKey === "serwer" && e.senderFrame?.url.startsWith(pathToFileURL(path.join(__dirname, "app")).toString());
ipcMain.handle("renger:klucz", e => { if (!swoj(e)) return null; try { return fs.readFileSync(KLUCZ, "utf8").slice(0, 4096); } catch (_) { return null; } });
ipcMain.handle("renger:klucz-usun", e => { if (swoj(e)) fs.rmSync(KLUCZ, { force: true }); });

function createWindow() {
  const win = new BrowserWindow({
    width: 1366, height: 860, minWidth: 380, minHeight: 600, title: cfg.title, backgroundColor: "#0d0f12",
    icon: path.join(__dirname, "build", "icon.ico"),
    webPreferences: { contextIsolation: true, nodeIntegration: false, sandbox: true, spellcheck: false, ...(appKey === "serwer" ? { preload: path.join(__dirname, "preload.js") } : {}) }
  });
  win.on("page-title-updated", e => e.preventDefault());
  // Linki zewnętrzne (mapa SOS, pobieranie) w przeglądarce systemowej
  win.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith("https://")) shell.openExternal(url);
    // raport PDF (okno do druku) i pliki z magazynu pobrane przez storage-gateway (blob:)
    return { action: url === "about:blank" || url === "" || url.startsWith("blob:file://") || url.startsWith("blob:null") ? "allow" : "deny" };
  });
  win.webContents.on("will-navigate", (e, url) => { if (!url.startsWith("file://")) { e.preventDefault(); if (url.startsWith("https://")) shell.openExternal(url); } });
  win.loadFile(path.join(__dirname, "app", cfg.entry), cfg.hash ? { hash: cfg.hash } : { query: { app: appKey } });
}

app.whenReady().then(() => {
  // Biblioteka supabase-js z pakietu instalacyjnego zamiast z CDN
  protocol.handle("https", req => req.url.startsWith(SUPABASE_CDN)
    ? net.fetch(LOCAL_SUPABASE)
    : net.fetch(req, { bypassCustomProtocolHandlers: true }));
  Menu.setApplicationMenu(Menu.buildFromTemplate([
    { label: "Program", submenu: [{ role: "reload", label: "Odśwież" }, { role: "togglefullscreen", label: "Pełny ekran" }, { type: "separator" }, { role: "quit", label: "Zamknij" }] },
    { label: "Widok", submenu: [{ role: "zoomIn", label: "Powiększ" }, { role: "zoomOut", label: "Pomniejsz" }, { role: "resetZoom", label: "Rozmiar domyślny" }] }
  ]));
  createWindow();
  app.on("activate", () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });
});
app.on("second-instance", () => { const w = BrowserWindow.getAllWindows()[0]; if (w) { if (w.isMinimized()) w.restore(); w.focus(); } });
app.on("window-all-closed", () => app.quit());
