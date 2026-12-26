// Most między oknem a programem. Okno dostaje tylko opis połączenia i kilka wąskich poleceń (bez dostępu do plików i systemu).
const { contextBridge, ipcRenderer } = require("electron");
const w = (n, ...a) => ipcRenderer.invoke("renger:" + n, ...a).then(r => { if (r?.blad) throw new Error(r.blad); return r?.ok; });
const d = ipcRenderer.sendSync("renger:dane"), serwer = process.argv.includes("--renger-program=serwer");
if (d) contextBridge.exposeInMainWorld("renger", { ...d, szukaj: () => w("szukaj"), sprawdz: a => w("sprawdz", a), polacz: k => w("polacz", k), chmura: () => w("chmura"), ponow: () => w("ponow"), ...(d.test ? { kodTestowy: () => w("kod-testowy") } : {}), rozlacz: () => w("rozlacz"), zapiszTekst: (n, t) => w("zapisz-tekst", n, t),
  ...(serwer ? { utworz: x => w("utworz", x), folder: () => w("folder"), plikKopii: () => w("plik-kopii"), domyslnyFolder: () => w("domyslny-folder"), otworzFolder: f => w("otworz-folder", f), kluczStartowy: () => w("klucz-startowy"), zapora: () => w("zapora") } : {}) });
// Jednorazowy klucz startowy RC 1.5 z pliku obok programu – tylko Konfiguracja serwera
if (serwer) contextBridge.exposeInMainWorld("rengerStart", { klucz: () => ipcRenderer.invoke("renger:klucz"), usun: () => ipcRenderer.invoke("renger:klucz-usun") });
