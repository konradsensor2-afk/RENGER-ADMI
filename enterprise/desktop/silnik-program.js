// RENGER Serwer: działa w tle na tym komputerze (ikona przy zegarze), startuje razem z Windows.
const { app, BrowserWindow, Tray, Menu, nativeImage, safeStorage, dialog, shell } = require("electron");
const fs = require("fs"), path = require("path");
module.exports = ({ pol, ikona, wersja, wspolny, folderDanych, test = false }) => {
  // --zaloz: instalator zakłada serwer firmowy bez pytań (tylko gdy ten komputer nie ma jeszcze serwera ani połączenia z innym)
  if (process.argv.includes("--zaloz") && !pol.czytaj(pol.plikSerwer)?.folder && !pol.czytaj(pol.plik)) pol.pisz(pol.plikSerwer, { folder: folderDanych, tryb: "siec", nazwa: "RENGER Serwer" });
  const ust = pol.czytaj(pol.plikSerwer), folder = ust?.folder; let silnik = null, tray = null, koniec = false;
  const dz = path.join(wspolny, "serwer.log"), log = x => { try { if (fs.existsSync(dz) && fs.statSync(dz).size > 2e6) fs.renameSync(dz, dz + ".1"); fs.appendFileSync(dz, new Date().toISOString() + " " + String(x) + "\n"); } catch {} };
  const szyfr = { zamknij: t => safeStorage.isEncryptionAvailable() ? "s1:" + safeStorage.encryptString(t).toString("base64") : "p1:" + Buffer.from(t).toString("base64"),
    otworz: t => { const d = Buffer.from(t.slice(3), "base64"); return t.startsWith("s1:") ? safeStorage.decryptString(d) : d.toString(); } };
  async function stop(kod = 0) { if (koniec) return; koniec = true; log("Zatrzymywanie"); try { await Promise.race([silnik?.stop(), new Promise(r => setTimeout(r, 25000))]); } catch (e) { log(e.stack); } fs.rmSync(pol.plikDziala, { force: true }); app.exit(kod); }
  app.on("second-instance", (_, argv) => { if (argv.includes("--stop")) stop(); });
  app.on("window-all-closed", () => {});
  process.on("uncaughtException", e => log("Błąd: " + (e.stack || e))); process.on("unhandledRejection", e => log("Błąd: " + (e?.stack || e)));
  app.whenReady().then(async () => {
    if (process.argv.includes("--stop") || !folder) { fs.rmSync(pol.plikDziala, { force: true }); return app.exit(0); }
    try {
      const { Silnik, Testowe } = require(path.join(__dirname, "silnik", "silnik.cjs"));
      silnik = new Silnik({ dir: folder, zasoby: path.join(__dirname, "silnik"), szyfr, wersja, dziennik: log, porty: pol.porty }); silnik.wczytaj = require;
      await silnik.start({ tryb: ust.tryb }); if (ust.tryb || ust.nazwa) { if (ust.nazwa) { silnik.ust.nazwa = ust.nazwa; silnik.zapiszUst(); } pol.pisz(pol.plikSerwer, { folder }); }
      if (test) await Testowe.daneTestowe(silnik).catch(e => log("Dane testowe: " + e.message));
      if (!test) await silnik.kontoStartowe().catch(e => log("Konto startowe: " + (e.stack || e)));
      let czeka = !test && await silnik.startoweCzeka();
      const zapisz = () => pol.pisz(pol.plikDziala, { port: silnik.portLokalny, klucz: silnik.sek.publiczny, nazwa: silnik.ust.nazwa, start: silnik.klucz || null, startowe: czeka, pid: process.pid, ...(test && silnik.sek.test2fa ? { test2fa: silnik.sek.test2fa } : {}) });
      zapisz(); if (czeka) { const t = setInterval(async () => { if (await silnik.startoweCzeka().catch(() => true)) return; clearInterval(t); czeka = false; zapisz(); }, 2000); }
      let bylo = silnik.klucz; setInterval(() => { if (silnik.klucz !== bylo) { bylo = silnik.klucz; zapisz(); } }, 500);
    } catch (e) { log(e.stack || e); pol.pisz(pol.plikDziala, { blad: "Serwer nie uruchomił się: " + e.message }); dialog.showErrorBox("RENGER Serwer", "Serwer nie uruchomił się.\n\n" + e.message + "\n\nDane są w folderze:\n" + folder); return app.exit(1); }
    if (app.isPackaged && !test) app.setLoginItemSettings({ openAtLogin: true, path: process.execPath, args: ["--app=silnik"], name: "RENGER Serwer" });
    // Ukryte okno odbiera zamykanie Windows, żeby baza zdążyła się zamknąć
    const w = new BrowserWindow({ show: false, width: 200, height: 100 }); w.on("session-end", () => stop()); w.on("query-session-end", () => { silnik?.baza?.db.exec("checkpoint").catch(() => {}); });
    try { tray = new Tray(nativeImage.createFromPath(ikona).resize({ width: 16, height: 16 })); tray.setToolTip("RENGER Serwer działa");
      tray.setContextMenu(Menu.buildFromTemplate([{ label: "RENGER Serwer działa", enabled: false }, { type: "separator" },
        { label: "Zrób kopię teraz", click: () => silnik.kopia(true).then(f => tray.displayBalloon?.({ title: "RENGER Serwer", content: "Kopia gotowa: " + f })).catch(e => dialog.showErrorBox("Kopia", e.message)) },
        { label: "Pokaż folder kopii", click: () => shell.openPath(silnik.folderKopii()) }, { type: "separator" },
        { label: "Zatrzymaj serwer", click: async () => { const r = await dialog.showMessageBox({ type: "warning", buttons: ["Anuluj", "Zatrzymaj"], defaultId: 0, cancelId: 0, message: "Zatrzymać serwer RENGER?", detail: "Ochrona, Manager i telefony stracą połączenie do czasu ponownego uruchomienia." }); if (r.response === 1) stop(); } }])); } catch (e) { log("Ikona: " + e.message); }
  });
};
