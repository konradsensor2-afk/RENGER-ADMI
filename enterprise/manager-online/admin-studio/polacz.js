// RENGER RC 1.6: wybór miejsca zapisu (Konfiguracja serwera) i łączenie z serwerem (Ochrona, Manager).
// Działa w programach Windows (window.renger). W przeglądarce i na telefonie zostaje adres z config.js.
(() => {
  "use strict";
  const R = window.renger, p = R?.polaczenie;
  if (R && p?.rodzaj !== "chmura") window.RENGER_CONFIG = p?.url ? { supabaseUrl: p.url, supabasePublishableKey: p.klucz, serwer: p } : { brak: true };
  const S = window.RENGER_CONFIG?.serwer || null, DOM = "@renger.local";
  // Login bez e-maila: w bazie jako login@renger.local, na ekranie samo „login”
  const pelny = v => { v = String(v || "").trim().toLowerCase(); return !S || v.includes("@") || !v ? v : v.normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/ł/g, "l").replace(/\s+/g, ".") + DOM; };
  const krotki = v => String(v || "").endsWith(DOM) ? v.slice(0, -DOM.length) : String(v || "");
  window.RengerLogin = { serwer: S, wlasny: !!S, pelny, krotki, dobry: v => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(pelny(v)) };
  // Serwer na tym komputerze działa także bez żadnej sieci – nie przechodzimy wtedy w tryb offline
  if (S?.rodzaj === "lokalny") { Object.defineProperty(navigator, "onLine", { get: () => true, configurable: true }); addEventListener("offline", e => e.stopImmediatePropagation(), true); }
  if (!R) return;
  // Wersja testowa: gotowe konta na ekranie logowania (klik wpisuje dane) i aktualny kod 2FA Super Administratora
  if (R.test) { const dodaj = () => {
    const el = (t, x = {}, ...dz) => { const e = Object.assign(document.createElement(t), x); e.append(...dz); return e; }, RAMKA = "border:2px dashed #ff5a1f;border-radius:12px;padding:12px 14px;margin:0 0 14px;line-height:1.5";
    const v = document.querySelector("#viewLogin form") || document.querySelector("#viewLogin"), konta = [["Super Admin", "superadmin", R.test.hasloAdmina], ...(R.program === "manager" ? [["Komendant", "komendant", R.test.haslo]] : R.program === "ochrona" ? [["Ochroniarz", "ochrona", R.test.haslo]] : [])];
    if (v) { const b = el("div", { id: "testKonta" }, el("b", { textContent: "WERSJA TESTOWA – dane są zmyślone" })); b.style.cssText = RAMKA;
      for (const [nazwa, login, haslo] of konta) { const k = el("button", { type: "button", className: "btn sec sm", textContent: "Wpisz" }); k.dataset.konto = login; k.setAttribute("aria-label", "Wpisz dane konta " + login);
        k.onclick = () => { const h = document.querySelector("#loginPass"); if (h.closest(".hidden")) document.querySelector("#btnMode")?.click(); document.querySelector("#loginEmail").value = login; h.value = haslo; h.focus(); };
        const w = el("div", {}, el("span", {}, nazwa + ": ", el("b", { textContent: login }), " / ", el("b", { textContent: haslo })), k); w.style.cssText = "display:flex;gap:10px;align-items:center;justify-content:space-between;flex-wrap:wrap;margin-top:8px"; b.append(w); }
      v.prepend(b); }
    const m = document.querySelector("#viewMfa form") || document.querySelector("#viewMfa"); if (!m) return;
    const r = el("div", { id: "testKod" }); r.style.cssText = RAMKA; r.hidden = true; m.prepend(r);
    // W Konfiguracji kod bywa potrzebny także po zalogowaniu (ważne zmiany) – tam pokazujemy go w rogu okna
    const rog = R.program === "serwer" ? el("div", { id: "testKodRog" }) : null; if (rog) { rog.style.cssText = "position:fixed;right:14px;bottom:14px;z-index:60;background:#0d0f12;color:#e9edf2;border:2px dashed #ff5a1f;border-radius:12px;padding:8px 12px;font-size:14px"; rog.hidden = true; document.body.append(rog); }
    const odswiez = async () => { let k = null; try { k = await R.kodTestowy(); } catch {} const mfa = !document.querySelector("#viewMfa")?.classList.contains("hidden"), t = k && `Kod 2FA konta superadmin: ${k.kod} (zmieni się za ${k.sekund} s)`;
      r.hidden = !k; r.textContent = t ? "WERSJA TESTOWA. " + t : ""; if (rog) { rog.hidden = !k || mfa || document.querySelector("#viewApp")?.classList.contains("hidden"); rog.textContent = t || ""; } };
    odswiez(); setInterval(odswiez, 1000);
  }; document.readyState === "loading" ? addEventListener("DOMContentLoaded", dodaj) : dodaj(); }
  // Nowa instalacja: konto startowe czeka na pierwsze logowanie w Konfiguracji (podpowiedź tylko na komputerze z serwerem)
  if (R.startowe) { const dodaj = () => { const v = document.querySelector("#viewLogin form"); if (!v) return; const b = document.createElement("div"); b.id = "startKonto"; b.style.cssText = "border:2px solid #ff5a1f;border-radius:12px;padding:12px 14px;margin:0 0 14px;line-height:1.5";
    const mocno = t => Object.assign(document.createElement("b"), { textContent: t }), k = Object.assign(document.createElement("button"), { type: "button", className: "btn sec sm", textContent: "Wpisz" });
    if (R.program === "serwer") { k.style.marginTop = "8px"; k.onclick = () => { document.querySelector("#loginEmail").value = R.startowe.login; const h = document.querySelector("#loginPass"); h.value = R.startowe.haslo; h.focus(); };
      b.append(mocno("Pierwsze logowanie"), document.createElement("br"), "Login: ", mocno(R.startowe.login), " · Hasło: ", mocno(R.startowe.haslo), document.createElement("br"), "Potem zeskanujesz kod 2FA telefonem. W zakładce „Moje 2FA” zapisz kod odzyskiwania i zmień hasło.", document.createElement("br"), k); }
    else b.append("Pierwsze logowanie zrób w programie ", mocno("RENGER SERVER CONFIGURATION"), ". Tam ustawisz 2FA dla konta superadmin i dodasz ludzi.");
    v.prepend(b); }; document.readyState === "loading" ? addEventListener("DOMContentLoaded", dodaj) : dodaj(); }
  const esc = v => String(v ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  let d = null;
  function rama(html) { if (!d) { d = document.createElement("section"); d.id = "viewPolacz"; d.style.cssText = "position:fixed;inset:0;z-index:40;overflow:auto;background:#0d0f12;display:grid;place-items:center;padding:24px 16px"; document.body.appendChild(d); }
    d.innerHTML = `<div class="card" style="width:min(${R.program === "serwer" ? 980 : 620}px,100%);padding:28px">${html}<div class="msg" id="plMsg" role="status"></div></div>`; return id => d.querySelector("#" + id); }
  const msg = (t, k = "err") => { const m = d.querySelector("#plMsg"); m.textContent = t || ""; m.className = "msg " + (t ? k : ""); };
  const praca = async (b, tekst, f) => { const t = b.textContent; b.disabled = true; b.textContent = tekst; msg(""); try { return await f(); } catch (e) { msg(e.message); } finally { b.disabled = false; b.textContent = t; } };
  const STYL = `<style>#viewPolacz h1{font-size:30px;margin:0 0 6px}#viewPolacz .wybor{display:grid;gap:14px;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));margin:20px 0}#viewPolacz .wybor button{text-align:left;background:#0f1216;color:var(--text);border:2px solid var(--line);border-radius:14px;padding:20px;font:inherit;cursor:pointer}#viewPolacz .wybor button b{display:block;font-size:20px;margin:0 0 6px}#viewPolacz .wybor button span{color:var(--muted);line-height:1.45}#viewPolacz .wybor button.on{border-color:var(--acc);background:linear-gradient(135deg,#ff5a1f2e,#0f1216 70%)}#viewPolacz .wybor button:focus-visible{outline:2px solid #fff;outline-offset:2px}#viewPolacz .inne{border-top:1px solid var(--line);margin-top:22px;padding-top:14px}#viewPolacz .kod{font:800 34px Consolas,monospace;letter-spacing:.08em;margin:10px 0}#viewPolacz .serw{display:flex;gap:12px;align-items:center;border:1px solid var(--line);border-radius:12px;padding:12px 14px;margin-top:8px;background:#0f1216}</style>`;

  // ---------- Konfiguracja serwera: gdzie zapisywać ----------
  async function miejsce() {
    let tryb = null, folder = await R.domyslnyFolder();
    const $ = rama(STYL + `<h1>Gdzie zapisywać dane?</h1><p class="muted" style="margin:0">Awizacje, zdjęcia, patrole, konta i raporty. Hasła na razie nie potrzebujesz.</p>
      <div class="wybor" role="radiogroup" aria-label="Miejsce zapisu"><button type="button" role="radio" aria-checked="false" data-t="komputer"><b>Na tym komputerze</b><span>Ochrona i Manager działają na tym jednym komputerze. Bez sieci i telefonów.</span></button>
      <button type="button" role="radio" aria-checked="false" data-t="siec"><b>Serwer firmowy</b><span>Ten komputer zostaje serwerem. Inne komputery i telefony łączą się z nim w sieci firmy. Musi być stale włączony.</span></button></div>
      <div id="plDalej" class="hidden"><div class="row"><span class="muted">Folder danych:</span><code id="plFolder"></code><button class="btn sec sm" type="button" id="plZmien">Zmień folder</button></div>
      <div id="plNazwaBox"><label for="plNazwa">Nazwa serwera (zobaczą ją inne komputery)</label><input id="plNazwa" maxlength="60" value="SK NEXILIS" style="max-width:360px"></div><div class="row" style="margin-top:18px"><button class="btn big" type="button" id="plUtworz">Zainstaluj serwer</button></div></div>
      <div class="inne"><div class="row"><button class="btn sec sm" type="button" id="plSiec">Serwer działa już na innym komputerze</button><button class="btn sec sm" type="button" id="plChmura">Użyj Supabase CCTVG</button></div></div>`);
    $("plFolder").textContent = folder;
    d.querySelectorAll("[data-t]").forEach(b => b.onclick = () => { tryb = b.dataset.t; d.querySelectorAll("[data-t]").forEach(x => { x.classList.toggle("on", x === b); x.setAttribute("aria-checked", x === b); }); $("plDalej").classList.remove("hidden"); $("plNazwaBox").classList.toggle("hidden", tryb !== "siec"); $("plUtworz").textContent = tryb === "siec" ? "Zainstaluj serwer firmowy" : "Zapisuj na tym komputerze"; });
    $("plZmien").onclick = async () => { try { const f = await R.folder(); if (f) { folder = f.replace(/[\\/]+$/, "") + (/RENGER/i.test(f.split(/[\\/]/).pop()) ? "" : (f.includes("\\") ? "\\" : "/") + "RENGER-dane"); $("plFolder").textContent = folder; } } catch (e) { msg(e.message); } };
    $("plUtworz").onclick = e => praca(e.target, "Przygotowuję bazę, to potrwa do minuty…", () => R.utworz({ tryb, folder, nazwa: $("plNazwa").value }));
    $("plSiec").onclick = () => lacz(miejsce); $("plChmura").onclick = () => R.chmura();
  }
  // ---------- Łączenie z serwerem w sieci ----------
  async function lacz(wroc) {
    const $ = rama(STYL + `<h1>Połącz z serwerem</h1><p class="muted" style="margin:0">${R.program === "serwer" ? "Wybierz serwer firmowy w tej sieci." : "Ten komputer nie ma jeszcze wybranego serwera."}</p><div id="plLista" style="margin-top:18px"><p class="muted">Szukam serwera w sieci…</p></div>
      <form id="plReczny" style="margin-top:14px"><label for="plAdres">Adres serwera, jeśli nie ma go na liście</label><div class="row"><input id="plAdres" placeholder="np. 192.168.1.20" autocomplete="off" style="max-width:280px"><button class="btn sec" type="submit" id="plSprawdz">Sprawdź</button></div></form>
      <div class="inne"><div class="row">${wroc ? '<button class="btn sec sm" type="button" id="plWroc">Wróć</button>' : ""}<button class="btn sec sm" type="button" id="plOdswiez">Szukaj ponownie</button>${wroc ? "" : '<button class="btn sec sm" type="button" id="plChmura">Użyj Supabase CCTVG</button>'}</div></div>`);
    if (wroc) $("plWroc").onclick = wroc; else $("plChmura").onclick = () => R.chmura();
    const spr = (b, adres) => praca(b, "Łączę…", async () => porownaj(await R.sprawdz(adres), () => lacz(wroc)));
    $("plReczny").onsubmit = e => { e.preventDefault(); spr($("plSprawdz"), $("plAdres").value); };
    const szukaj = async () => { const box = $("plLista"); box.innerHTML = '<p class="muted">Szukam serwera w sieci…</p>'; let l = []; try { l = await R.szukaj(); } catch {} if (!box.isConnected) return;
      box.innerHTML = l.length ? l.map(x => `<div class="serw"><div><b>${esc(x.nazwa)}</b><div class="muted">${esc(x.adres)}</div></div><span style="flex:1"></span><button class="btn" type="button" data-a="${esc(x.adres)}">Połącz</button></div>`).join("") : '<p class="muted">Nie znalazłem serwera. Sprawdź, czy komputer z serwerem jest włączony i w tej samej sieci, albo wpisz jego adres.</p>';
      box.querySelectorAll("[data-a]").forEach(b => b.onclick = () => spr(b, b.dataset.a)); };
    $("plOdswiez").onclick = szukaj; szukaj();
  }
  function porownaj(s, wroc) {
    const $ = rama(STYL + `<h1>Czy kod się zgadza?</h1><p>Serwer <b>${esc(s.nazwa)}</b> (${esc(s.adres)}) ma kod:</p><div class="kod">${esc(s.kod)}</div><p class="muted">Ten sam kod pokazuje Konfiguracja serwera na komputerze z serwerem, w części „Serwer”. Jeśli jest inny, nie łącz się i zgłoś to administratorowi.</p>
      <div class="row" style="margin-top:16px"><button class="btn big" type="button" id="plTak">Kod jest taki sam – połącz</button><button class="btn sec" type="button" id="plNie">Wróć</button></div>`);
    $("plTak").onclick = e => praca(e.target, "Łączę…", () => R.polacz(s.kod)); $("plNie").onclick = wroc;
  }
  function problem(t) {
    const $ = rama(STYL + `<h1>Serwer nie działa</h1><p>${esc(t)}</p><div class="row" style="margin-top:16px"><button class="btn big" type="button" id="plPonow">Spróbuj ponownie</button></div>`); $("plPonow").onclick = e => praca(e.target, "Uruchamiam serwer…", () => R.ponow());
  }
  window.RengerPolacz = { potrzebne: !p, pokaz: () => R.blad ? problem(R.blad) : R.program === "serwer" ? miejsce() : lacz(null), zmien: () => lacz(null) };
})();
