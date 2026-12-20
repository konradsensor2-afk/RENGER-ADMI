const {app,BrowserWindow,Menu,ipcMain,dialog}=require('electron');
const fs=require('fs'),path=require('path');
let setup, active;
const configPath=()=>path.join(app.getPath('userData'),'site.json');
function validate(value){
 const u=new URL(String(value).trim());
 if(u.protocol!=='https:'||u.username||u.password||u.search||u.hash||u.pathname!=='/'||!u.hostname.includes('.')||
 ['konradszewcctvg.org','twoj-portal.example'].includes(u.hostname)||
 /\.(supabase\.co|vercel\.app|konradszewcctvg\.org)$/.test(u.hostname)) throw Error('Wymagana własna domena HTTPS portalu SK Nexilis, bez ścieżki.');
 return u.origin;
}
function readConfig(){try{return validate(JSON.parse(fs.readFileSync(configPath(),'utf8')).portal)}catch{return null}}
function openSetup(){
 if(setup&&!setup.isDestroyed()){setup.focus();return}
 setup=new BrowserWindow({width:720,height:570,title:'RENGER • Konfiguracja IT',webPreferences:{preload:path.join(__dirname,'preload.js'),contextIsolation:true,nodeIntegration:false,sandbox:true}});
 setup.loadFile('config.html');setup.webContents.setWindowOpenHandler(()=>({action:'deny'}));setup.webContents.on('will-navigate',e=>e.preventDefault());
 setup.on('closed',()=>{setup=null});
}
function portal(role='manager'){
 const origin=readConfig();if(!origin){openSetup();return}
 if(active&&!active.isDestroyed())active.close();
 active=new BrowserWindow({width:1440,height:900,title:'RENGER SK NEXILIS',webPreferences:{contextIsolation:true,nodeIntegration:false,sandbox:true}});
 active.webContents.setWindowOpenHandler(()=>({action:'deny'}));
 active.webContents.on('will-navigate',(e,url)=>{try{if(new URL(url).origin!==origin)e.preventDefault()}catch{e.preventDefault()}});
 active.loadURL(origin+(role==='ochrona'?'/ochrona.html':'/index.html')).catch(()=>dialog.showErrorBox('Brak połączenia','Sprawdź firmowy HTTPS. Brak połączenia nie oznacza braku awizacji.'));
}
ipcMain.handle('renger-save-config',(evt,value)=>{
 if(!setup||evt.sender!==setup.webContents)throw Error('Nieautoryzowana konfiguracja');
 const origin=validate(value); fs.writeFileSync(configPath(),JSON.stringify({portal:origin}),{mode:0o600});return true;
});
ipcMain.handle('renger-read-config',evt=>{if(!setup||evt.sender!==setup.webContents)throw Error('Brak dostępu');return readConfig()});
ipcMain.handle('renger-open-role',(evt,role)=>{if(!setup||evt.sender!==setup.webContents)throw Error('Brak dostępu');portal(role==='ochrona'?'ochrona':'manager');setup.close();return true});
app.whenReady().then(()=>{
 Menu.setApplicationMenu(Menu.buildFromTemplate([{label:'RENGER',submenu:[{label:'Manager',click:()=>portal('manager')},{label:'Ochrona',click:()=>portal('ochrona')},{label:'Konfiguracja IT',click:openSetup},{role:'quit'}]}]));
 if(readConfig())portal();else openSetup();
});
app.on('window-all-closed',()=>app.quit());
