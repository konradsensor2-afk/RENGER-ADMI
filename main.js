const { app, BrowserWindow, shell } = require("electron");
const path = require("path");

// Program otwiera zawsze aktualną wersję panelu z internetu (poprawki trafiają do klientów
// bez nowego instalatora). Bez internetu ładuje kopię zapisaną w instalatorze.
const APP_URL = "https://renger-manager.vercel.app/";

// Hosty, które muszą otwierać się w oknie programu (logowanie Google, Supabase).
const IN_APP_HOSTS = [
  "renger-manager.vercel.app",
  "accounts.google.com",
  "oauth2.googleapis.com",
  "asuczudczefjjrubjxzh.supabase.co"
];

function isInAppUrl(url) {
  try { return IN_APP_HOSTS.includes(new URL(url).hostname); } catch (_) { return false; }
}

function createWindow() {
  const win = new BrowserWindow({
    width: 1440,
    height: 900,
    minWidth: 1024,
    minHeight: 700,
    title: "RENGER MANAGER — Chmura Google & Live Sync 15s",
    backgroundColor: "#050a0b",
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, "preload.js"),
      contextIsolation: true,
      nodeIntegration: false
    }
  });

  // Google blokuje logowanie w oknach, które przedstawiają się jako "Electron".
  const chromeUA = win.webContents.getUserAgent().replace(/\s*Electron\/[\d.]+/i, "").replace(/\s*renger[^\s]*\/[\d.]+/i, "");
  win.webContents.setUserAgent(chromeUA);

  win.loadURL(APP_URL).catch(() => win.loadFile("index.html"));
  win.webContents.on("did-fail-load", (_e, code, _desc, url, isMainFrame) => {
    if (isMainFrame && url && url.startsWith(APP_URL) && code !== -3) win.loadFile("index.html");
  });

  win.webContents.setWindowOpenHandler(({ url }) => {
    // Okienko logowania Google (Dysk Google) zostaje w programie
    if (isInAppUrl(url)) {
      return {
        action: "allow",
        overrideBrowserWindowOptions: { width: 520, height: 720, autoHideMenuBar: true, parent: win }
      };
    }
    // Gmail, tel:, sms:, mailto: i inne strony — w domyślnej przeglądarce / aplikacji
    if (/^(https?:|mailto:|tel:|sms:)/i.test(url)) {
      shell.openExternal(url);
      return { action: "deny" };
    }
    return { action: "deny" };
  });

  // Linki mailto:/tel: i obce strony otwierane w głównym oknie → poza programem
  win.webContents.on("will-navigate", (event, url) => {
    if (url.startsWith("file:") || isInAppUrl(url)) return;
    event.preventDefault();
    if (/^(https?:|mailto:|tel:|sms:)/i.test(url)) shell.openExternal(url);
  });

  win.webContents.on("did-create-window", child => {
    child.webContents.setUserAgent(chromeUA);
  });
}

app.whenReady().then(() => {
  createWindow();
  app.on("activate", () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on("window-all-closed", () => {
  if (process.platform !== "darwin") app.quit();
});
