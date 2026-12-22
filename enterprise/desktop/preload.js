// Most dla programu Server Configuration: jednorazowy klucz startowy z pliku obok programu. Inne programy go nie dostają.
const { contextBridge, ipcRenderer } = require("electron");
contextBridge.exposeInMainWorld("rengerStart", { klucz: () => ipcRenderer.invoke("renger:klucz"), usun: () => ipcRenderer.invoke("renger:klucz-usun") });
