const { contextBridge } = require("electron");

contextBridge.exposeInMainWorld("rengerDesktop", {
  platform: process.platform,
  isElectron: true
});
