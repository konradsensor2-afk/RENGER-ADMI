// Powiadomienia na żywo bez sieci: „gniazdo” to para obiektów w tej samej stronie
const zd = () => { const l = {}; return { on(n, f) { (l[n] ||= []).push(f); return this; }, emit(n, ...a) { for (const f of l[n] || []) f(...a); } }; };
export class WebSocketServer { constructor() { Object.assign(this, zd()); } handleUpgrade(q, s, h, cb) { cb(s); } close() {} }
/** klient: { onOpen, onMessage, onClose } – zwraca { send, close } dla okna programu */
export function polaczGniazdo(nazywo, klient) {
  const s = Object.assign(zd(), { readyState: 1, send: t => setTimeout(() => klient.onMessage(t)), terminate() { if (s.readyState !== 1) return; s.readyState = 3; s.emit("close"); setTimeout(() => klient.onClose()); } }); s.close = s.terminate;
  nazywo.polacz(null, s, null); setTimeout(() => klient.onOpen()); return { send: d => s.readyState === 1 && s.emit("message", d), close: () => s.terminate() };
}
