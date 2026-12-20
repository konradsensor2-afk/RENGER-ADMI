const {contextBridge,ipcRenderer}=require('electron');
contextBridge.exposeInMainWorld('rengerSetup',{save:u=>ipcRenderer.invoke('renger-save-config',u),read:()=>ipcRenderer.invoke('renger-read-config'),open:r=>ipcRenderer.invoke('renger-open-role',r)});
