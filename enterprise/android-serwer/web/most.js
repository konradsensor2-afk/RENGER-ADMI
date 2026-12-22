// Most między ekranami Konfiguracji serwera a aplikacją Android (te same nazwy poleceń co w programie Windows).
(() => {
  "use strict"; const A = window.RengerAndroid; if (!A) return; const cz = new Map(); let n = 0;
  window.__renger = (id, ok, blad) => { const x = cz.get(id); cz.delete(id); if (x) blad ? x[1](new Error(blad)) : x[0](ok); };
  const w = (nazwa, ...a) => new Promise((ok, zle) => { cz.set(++n, [ok, zle]); A.wywolaj(n, nazwa, JSON.stringify(a)); }), d = JSON.parse(A.dane()); if (!d) return;
  window.renger = { ...d, kluczStartowy: () => w("kluczStartowy"), zapiszTekst: (a, b) => w("zapiszTekst", a, b), zapiszKopie: p => w("zapiszKopie", p), plikKopii: () => w("plikKopii"), bateria: () => w("bateria"), ponow: () => w("ponow"), rozlacz: () => w("ponow") };
})();
