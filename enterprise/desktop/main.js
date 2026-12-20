// SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG – program Windows (Electron)
// Bez telemetrii, bez zdalnej blokady, bez ukrytego dostępu. Kod: SK Nexilis (licencja Enterprise Lifetime).
const { app, BrowserWindow, shell, protocol, net, Menu } = require("electron");
const path = require("path");
const { pathToFileURL } = require("url");
const pkg = require("./package.json");

const APPS = {
  ochrona:      { entry: "operacje/index.html",     title: "RENGER OCHRONA · SK NEXILIS POLAND" },
  manager:      { entry: "operacje/index.html",     title: "RENGER MANAGER · SK NEXILIS POLAND" },
  konfigurator: { entry: "admin-studio/index.html", title: "RENGER KONFIGURATOR SERWERA · SK NEXILIS POLAND" }
};
const cfg = APPS[pkg.rengerApp] || APPS.manager;
const SUPABASE_CDN = "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2";
const LOCAL_SUPABASE = pathToFileURL(path.join(__dirname, "app", "vendor", "supabase.js")).toString();

if (!app.requestSingleInstanceLock()) app.quit();

function createWindow() {
  const win = new BrowserWindow({
    width: 1366, height: 860, minWidth: 380, minHeight: 600, title: cfg.title, backgroundColor: "#0d0f12",
    icon: path.join(__dirname, "build", "icon.ico"),
    webPreferences: { contextIsolation: true, nodeIntegration: false, sandbox: true, spellcheck: false }
  });
  win.on("page-title-updated", e => e.preventDefault());
  // Linki zewnętrzne (mapa SOS, pobieranie) w przeglądarce systemowej
  win.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith("https://")) shell.openExternal(url);
    return { action: url === "about:blank" || url === "" ? "allow" : "deny" }; // raport PDF (okno do druku)
  });
  win.webContents.on("will-navigate", (e, url) => { if (!url.startsWith("file://")) { e.preventDefault(); if (url.startsWith("https://")) shell.openExternal(url); } });
  win.loadFile(path.join(__dirname, "app", cfg.entry));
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
