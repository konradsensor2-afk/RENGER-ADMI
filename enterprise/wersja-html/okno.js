// Ładowane w każdym oknie programu przed innymi skryptami: łączy ekrany z silnikiem na stronie głównej.
(() => {
  const G = window.parent.RENGER_HTML, program = window.RENGER_PROGRAM, pamiec = new Map();
  // Każde okno ma własną pamięć – logowanie w Managerze nie miesza się z logowaniem w Ochronie
  const schowek = { getItem: k => pamiec.has(String(k)) ? pamiec.get(String(k)) : null, setItem: (k, v) => { pamiec.set(String(k), String(v)); }, removeItem: k => { pamiec.delete(String(k)); }, clear: () => pamiec.clear(), key: i => [...pamiec.keys()][i] ?? null, get length() { return pamiec.size; } };
  for (const n of ["localStorage", "sessionStorage"]) Object.defineProperty(window, n, { value: schowek, configurable: true });
  const sieciowy = window.fetch.bind(window);
  window.fetch = async (u, o) => { const a = String(u?.url || u); if (!a.startsWith(G.serwer.url)) return sieciowy(u, o);
    const q = new Request(u, o), w = await G.silnik.zapytaj(a, q.method, Object.fromEntries(q.headers), new Uint8Array(await q.arrayBuffer())); return new Response([204, 304].includes(w.status) ? null : new Uint8Array(w.tresc), { status: w.status, headers: w.naglowki }); };
  window.WebSocket = class { static CONNECTING = 0; static OPEN = 1; static CLOSING = 2; static CLOSED = 3;
    constructor(url) { this.url = url; this.readyState = 0; this.g = G.silnik.gniazdo({ onOpen: () => { this.readyState = 1; this.onopen?.({}); }, onMessage: d => this.onmessage?.({ data: d }), onClose: () => { this.readyState = 3; this.onclose?.({ code: 1000, reason: "", wasClean: true }); } }); }
    send(d) { this.g.send(d); } close() { this.g.close(); } };
  history.replaceState = history.pushState = () => {};   // okno bez własnego adresu – zakładki i tak pamięta program
  const nie = async () => { throw new Error("To działa dopiero w programie zainstalowanym na komputerze."); };
  window.RENGER_APP_SRV = true;
  window.renger = { program, startowe: null, blad: null, wersja: "1.6.2", polaczenie: { rodzaj: "lokalny", ...G.serwer }, test: { haslo: "Proba-2026-ok", hasloAdmina: "superadmin123" }, kodTestowy: async () => G.silnik.kod2fa(), kluczStartowy: async () => G.silnik.kluczStartowy(),
    szukaj: async () => [], sprawdz: nie, polacz: nie, chmura: nie, ponow: nie, rozlacz: nie, utworz: nie, folder: nie, plikKopii: nie, domyslnyFolder: async () => "RENGER-dane", otworzFolder: nie, zapora: nie,
    zapiszTekst: async (n, t) => { const a = document.createElement("a"); a.href = URL.createObjectURL(new Blob([t], { type: "text/plain" })); a.download = n; a.click(); return true; } };
})();
