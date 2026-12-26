// SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG – program Windows (Electron)
// Bez telemetrii, bez zdalnej blokady, bez ukrytego dostępu. Kod: SK Nexilis (licencja Enterprise Lifetime).
const { app, BrowserWindow, shell, protocol, net, Menu, ipcMain, dialog, session, screen } = require("electron");
const fs = require("fs");
const path = require("path");
const { pathToFileURL } = require("url");
const { createHash } = require("crypto");
const pkg = require("./package.json");

const APPS = {
  ochrona: { entry: "operacje/index.html",     title: "RENGER OCHRONA · SK NEXILIS POLAND" },
  manager: { entry: "operacje/index.html",     title: "RENGER MANAGER · SK NEXILIS POLAND" },
  studio:  { entry: "admin-studio/index.html", title: "RENGER ADMINISTRATOR STUDIO · SK NEXILIS POLAND" },
  // RC 1.3: osobny program do konfiguracji infrastruktury – otwiera Studio w zakładce SERVER CONFIGURATION
  serwer:  { entry: "admin-studio/index.html", hash: "konta", title: "RENGER SERVER CONFIGURATION · SK NEXILIS POLAND" }
};
APPS.konfigurator = APPS.serwer; // zgodność z instalacjami RC 1.2
// RC 1.6: serwer w tle na zwykłym Windows (baza, logowanie, pliki) – bez okna
APPS.silnik = { title: "RENGER SERWER" };
// RC 1.3: jeden instalator „RENGER” – wspólny silnik, program wybierany parametrem skrótu --app=manager|ochrona|studio|serwer
const argApp = (process.argv.find(a => a.startsWith("--app=")) || "").slice(6);
const appKey = APPS[argApp] ? argApp : (APPS[pkg.rengerApp] ? pkg.rengerApp : "manager");
const cfg = APPS[appKey];
// Wersja testowa: osobny folder danych, porty i nazwa – może działać obok prawdziwej i nigdy nie łączy się z jej danymi
const TEST = pkg.rengerTest === true, MARKA = TEST ? "RENGER TEST" : "RENGER", FOLDER_DANYCH = TEST ? "RENGER-test-dane" : "RENGER-dane"; if (TEST) cfg.title = "WERSJA TESTOWA · " + cfg.title;
// osobne dane i blokada pojedynczego uruchomienia dla każdego programu
app.setPath("userData", path.join(app.getPath("appData"), MARKA, appKey));
app.setAppUserModelId("pl.sknexilis.renger." + (TEST ? "test." : "") + appKey);
const WSPOLNY = path.join(app.getPath("appData"), MARKA), pol = require("./polaczenie.js")(WSPOLNY, TEST ? { udp: 47915, siec: 47916, lokalny: 47917 } : undefined), IKONA = path.join(__dirname, "build", "icon.ico");
const SUPABASE_CDN = "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2";
const LOCAL_SUPABASE = pathToFileURL(path.join(__dirname, "app", "vendor", "supabase.js")).toString();

const ZAMKNIJ = process.argv.includes("--zamknij");   // instalator prosi otwarty program o zamknięcie przed aktualizacją
if (!app.requestSingleInstanceLock(process.argv) || ZAMKNIJ) app.exit(0);
else if (appKey === "silnik") require("./silnik-program.js")({ pol, ikona: IKONA, wersja: pkg.version, wspolny: WSPOLNY, folderDanych: path.join(process.env.LOCALAPPDATA || app.getPath("appData"), FOLDER_DANYCH), test: TEST });
else program();

function program() {
const EXE = app.isPackaged ? [process.execPath, []] : [process.execPath, [__dirname, ...process.argv.filter(x => x === "--no-sandbox")]];   // tryb testowy na Linuksie
let polaczenie = null, start = null, blad = null;
const wlasny = e => e.senderFrame?.url.startsWith(pathToFileURL(path.join(__dirname, "app")).toString());
/** Ustala serwer przed otwarciem okna. Serwer na tym komputerze jest w razie potrzeby uruchamiany. */
async function ustal() {
  if (TEST && !fs.existsSync(pol.plik) && !fs.existsSync(pol.plikSerwer)) pol.pisz(pol.plikSerwer, { folder: path.join(process.env.LOCALAPPDATA || app.getPath("appData"), FOLDER_DANYCH), tryb: "komputer", nazwa: "RENGER TEST" });
  polaczenie = null; start = null; blad = null; const z = pol.czytaj(pol.plik), lok = pol.czytaj(pol.plikSerwer);
  try {
    if (z?.rodzaj === "chmura" && appKey !== "serwer") polaczenie = { rodzaj: "chmura" };
    else if (z?.rodzaj === "chmura") polaczenie = { rodzaj: "chmura" };
    else if (z?.rodzaj === "siec") polaczenie = { ...z, url: `https://${z.host}:${z.port}` };
    else if (lok?.folder) { const d = await pol.uruchomSerwer(EXE[0], [...EXE[1], "--app=silnik"]); polaczenie = { rodzaj: "lokalny", url: "http://127.0.0.1:" + d.port, klucz: d.klucz, nazwa: d.nazwa }; start = d.start; }
  } catch (e) { blad = e.message; }
}
const dane = () => ({ program: appKey, startowe: polaczenie?.rodzaj === "lokalny" && pol.czytaj(pol.plikDziala)?.startowe ? { login: "superadmin", haslo: "superadmin123" } : null, polaczenie: polaczenie && { rodzaj: polaczenie.rodzaj, url: polaczenie.url, klucz: polaczenie.klucz, nazwa: polaczenie.nazwa, kod: polaczenie.kod, adres: polaczenie.host }, blad, wersja: pkg.version, test: TEST ? { haslo: "Proba-2026-ok", hasloAdmina: "superadmin123" } : null });
ipcMain.on("renger:dane", e => { e.returnValue = wlasny(e) ? dane() : null; });
const na = (n, f, tylkoSerwer = false) => ipcMain.handle("renger:" + n, async (e, ...a) => { if (!wlasny(e) || (tylkoSerwer && appKey !== "serwer")) return { blad: "Niedozwolone" }; try { return { ok: await f(BrowserWindow.fromWebContents(e.sender), ...a) }; } catch (x) { return { blad: x.message }; } });
let doPolaczenia = null;
na("szukaj", () => pol.szukaj());
na("sprawdz", async (_, adres) => { const s = await pol.sprawdz(adres); doPolaczenia = s; return { nazwa: s.nazwa, kod: s.kod, adres: s.host }; });
na("polacz", async (w, kod) => { if (!doPolaczenia || doPolaczenia.kod !== kod) throw new Error("Najpierw sprawdź serwer"); pol.pisz(pol.plik, { rodzaj: "siec", ...doPolaczenia }); await ustal(); wczytaj(w); });
na("chmura", async w => { if (TEST) throw new Error("Wersja testowa działa tylko na danych testowych."); pol.pisz(pol.plik, { rodzaj: "chmura" }); await ustal(); wczytaj(w); });
// Wersja testowa: aktualny kod 2FA konta superadmin (tylko serwer testowy na tym komputerze)
na("kod-testowy", () => { const s = TEST && polaczenie?.rodzaj === "lokalny" ? pol.czytaj(pol.plikDziala)?.test2fa : null; return s ? { kod: require("./totp.js")(s), sekund: 30 - Math.floor(Date.now() / 1000) % 30 } : null; });
na("ponow", async w => { await ustal(); wczytaj(w); });
na("rozlacz", async w => { fs.rmSync(pol.plik, { force: true }); await ustal(); wczytaj(w); });
na("folder", async w => { const r = await dialog.showOpenDialog(w, { title: "Wybierz folder", properties: ["openDirectory", "createDirectory"] }); return r.canceled ? null : r.filePaths[0]; }, true);
na("plik-kopii", async w => { const r = await dialog.showOpenDialog(w, { title: "Wybierz kopię RENGER", properties: ["openFile"], filters: [{ name: "Kopia RENGER", extensions: ["gz", "renger-kopia"] }] }); return r.canceled ? null : r.filePaths[0]; }, true);
na("domyslny-folder", () => path.join(process.env.LOCALAPPDATA || app.getPath("appData"), FOLDER_DANYCH), true);
na("otworz-folder", (_, f) => shell.openPath(String(f)), true);
na("zapisz-tekst", async (w, nazwa, tresc) => { const r = await dialog.showSaveDialog(w, { defaultPath: String(nazwa).replace(/[^\p{L}\p{N} ._-]/gu, "_") }); if (r.canceled) return false; fs.writeFileSync(r.filePath, String(tresc), "utf8"); return true; });
na("utworz", async (w, { tryb, folder, nazwa }) => {
  if (!["komputer", "siec"].includes(tryb)) throw new Error("Wybierz miejsce zapisu"); if (pol.czytaj(pol.plikSerwer)?.folder) throw new Error("Serwer na tym komputerze już istnieje");
  folder = path.resolve(folder || path.join(process.env.LOCALAPPDATA || app.getPath("appData"), FOLDER_DANYCH)); if (/^\\\\/.test(folder)) throw new Error("Wybierz dysk tego komputera, nie folder sieciowy"); if (/onedrive|dropbox|google drive/i.test(folder)) throw new Error("Nie wybieraj folderu synchronizowanego z chmurą – baza mogłaby się uszkodzić. Wybierz zwykły folder na dysku.");
  fs.mkdirSync(folder, { recursive: true }); fs.accessSync(folder, fs.constants.W_OK); pol.pisz(pol.plikSerwer, { folder, tryb, nazwa: String(nazwa || "").trim().slice(0, 60) || "RENGER Serwer" }); fs.rmSync(pol.plik, { force: true });
  await ustal(); if (blad) { const b = blad; if (!fs.existsSync(path.join(folder, "baza"))) fs.rmSync(pol.plikSerwer, { force: true }); throw new Error(b); } wczytaj(w); }, true);
na("klucz-startowy", async () => pol.czytaj(pol.plikDziala)?.start || null, true);
// Zapora Windows: zgoda administratora (okno Windows), dostęp tylko z sieci lokalnej
na("zapora", () => new Promise((ok, zle) => { if (process.platform !== "win32") return zle(new Error("Dostępne tylko w Windows"));
  const cmd = `Start-Process -FilePath netsh -ArgumentList 'advfirewall firewall delete rule name="${TEST ? "RENGER TEST Serwer" : "RENGER Serwer"}"' -Verb RunAs -WindowStyle Hidden -Wait; Start-Process -FilePath netsh -ArgumentList 'advfirewall firewall add rule name="${TEST ? "RENGER TEST Serwer" : "RENGER Serwer"}" dir=in action=allow program="${process.execPath.replace(/'/g, "''")}" remoteip=localsubnet profile=any enable=yes' -Verb RunAs -WindowStyle Hidden -Wait`;
  require("child_process").execFile("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", cmd], { windowsHide: true, timeout: 120000 }, e => e ? zle(new Error("Windows nie zmienił zapory. Potrzebna jest zgoda administratora komputera.")) : ok(true)); }), true);

// Klucz startowy RC 1.5 (konfiguracja przez Supabase CCTVG): plik kopiowany przez instalator do folderu programu
const KLUCZ = path.join(app.isPackaged ? path.dirname(process.execPath) : __dirname, "klucz_startowy.json");
const swoj = e => appKey === "serwer" && wlasny(e);
ipcMain.handle("renger:klucz", e => { if (!swoj(e)) return null; try { return fs.readFileSync(KLUCZ, "utf8").slice(0, 4096); } catch (_) { return null; } });
ipcMain.handle("renger:klucz-usun", e => { if (swoj(e)) fs.rmSync(KLUCZ, { force: true }); });

const wczytaj = w => w.loadFile(path.join(__dirname, "app", cfg.entry), cfg.hash ? { hash: cfg.hash, query: { t: String(Date.now()) } } : { query: { app: appKey, t: String(Date.now()) } });
function createWindow() {
  const p = screen.getPrimaryDisplay().workAreaSize, rozmiar = { width: Math.min(1920, p.width), height: Math.min(1080, p.height) };   // Full HD, na mniejszym ekranie – cały ekran
  const win = new BrowserWindow({
    ...rozmiar, minWidth: 380, minHeight: 600, title: cfg.title, backgroundColor: "#0d0f12", icon: IKONA, show: false,
    webPreferences: { contextIsolation: true, nodeIntegration: false, sandbox: true, spellcheck: false, preload: path.join(__dirname, "preload.js"), additionalArguments: ["--renger-program=" + appKey] }
  });
  win.maximize(); win.show();   // pełny ekran roboczy, np. 1920×1080
  win.on("page-title-updated", e => e.preventDefault());
  // Linki zewnętrzne (mapa SOS, pobieranie) w przeglądarce systemowej
  win.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith("https://")) shell.openExternal(url);
    // raport PDF (okno do druku) i pliki z magazynu pobrane przez storage-gateway (blob:)
    return { action: url === "about:blank" || url === "" || url.startsWith("blob:file://") || url.startsWith("blob:null") ? "allow" : "deny" };
  });
  win.webContents.on("will-navigate", (e, url) => { if (!url.startsWith("file://")) { e.preventDefault(); if (url.startsWith("https://")) shell.openExternal(url); } });
  if (pol.czytaj(pol.plikSerwer)?.folder && !polaczenie) win.loadURL("data:text/html;charset=utf-8," + encodeURIComponent('<body style="margin:0;height:100vh;display:grid;place-items:center;background:#0d0f12;color:#e9edf2;font:600 22px Segoe UI,sans-serif">Uruchamiam serwer RENGER…</body>'));
  ustal().then(() => wczytaj(win));
}

app.whenReady().then(() => {
  // Serwer firmowy ma własny certyfikat: ufamy tylko temu, którego kod porównano przy łączeniu. Inne adresy – zwykłe zasady.
  session.defaultSession.setCertificateVerifyProc((q, ok) => {
    if (polaczenie?.rodzaj !== "siec" || q.hostname !== polaczenie.host) return ok(-3);
    ok(createHash("sha256").update(Buffer.from(q.certificate.data.replace(/-----[^-]+-----|\s/g, ""), "base64")).digest("base64") === polaczenie.odcisk ? 0 : -2);
  });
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
app.on("second-instance", (_, argv) => { if (argv.includes("--zamknij")) { setTimeout(() => app.exit(0), 3000); return app.quit(); } const w = BrowserWindow.getAllWindows()[0]; if (w) { if (w.isMinimized()) w.restore(); w.focus(); } });
app.on("window-all-closed", () => app.quit());
}
