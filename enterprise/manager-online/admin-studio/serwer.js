// RENGER RC 1.4: połączenie z serwerem firmowym. Konto jest w Supabase CCTVG, dane – na serwerze firmowym.
// Funkcja serwera most-logowania wymienia token konta na sesję serwera (sprawdza blokadę, rolę i 2FA).
window.RengerSerwer = (() => {
  "use strict";
  const INFO = "renger_serwer_info", UID = "renger_serwer_uid", BRIDGE_MS = 30 * 60000;
  const get = k => { try { return JSON.parse(localStorage.getItem(k) || "null"); } catch (_) { return null; } };
  const set = (k, v) => { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, JSON.stringify(v)); } catch (_) {} };
  let db = null, key = "", uid = null, at = 0, busy = null;
  const fail = (code, msg) => Object.assign(new Error(msg), { code });
  const net = m => /fetch|network|load failed|timeout/i.test(m || "");

  async function connect(auth, { force = false, persist = true } = {}) {
    if (busy) { const r = await busy.catch(() => null); if (r && !force) return r; }
    busy = run(auth, force, persist); try { return await busy; } finally { busy = null; }
  }
  async function run(auth, force, persist) {
    let info = get(INFO);
    if (navigator.onLine) {
      const { data, error } = await auth.rpc("sk_server_info");
      if (!error) { info = data?.url && data?.publishable ? { url: data.url, publishable: data.publishable } : null; set(INFO, info); }
      else if (!net(error.message)) throw fail("konto", error.message);
    }
    if (!info) throw fail("brak", "Serwer firmowy nie jest jeszcze podłączony. Adres serwera ustawia administrator w Server Configuration → E-maile i serwer.");
    const k = info.url + "|" + info.publishable + "|" + persist;
    if (!db || key !== k) {
      db = window.supabase.createClient(info.url, info.publishable, { auth: { persistSession: persist, autoRefreshToken: true, detectSessionInUrl: false, storageKey: "renger-serwer-sesja" } });
      key = k; at = 0; uid = get(UID);
    }
    const { data: { session } } = await db.auth.getSession();
    if (session && uid && !force && (Date.now() - at < BRIDGE_MS || !navigator.onLine)) return { db, uid, info };
    if (!navigator.onLine) throw fail("siec", "Brak internetu, a na tym komputerze nie ma jeszcze sesji serwera firmowego.");
    const { data: a } = await auth.auth.getSession();
    const { data, error } = await db.functions.invoke("most-logowania", { body: { token: a.session?.access_token || "" } });
    if (error || data?.error) {
      const body = await error?.context?.json?.().catch(() => null), msg = body?.error || data?.error;
      if (error?.context?.status === 403 || error?.context?.status === 401) { await drop(); throw fail("odmowa", msg || "Serwer firmowy odmówił dostępu."); }
      if (session && uid && !force) return { db, uid, info };   // chwilowa awaria mostu – ważna sesja działa dalej
      throw fail("siec", msg || "Brak połączenia z serwerem firmowym (" + info.url + ").");
    }
    const { error: se } = await db.auth.setSession({ access_token: data.access_token, refresh_token: data.refresh_token });
    if (se) throw fail("siec", se.message);
    uid = data.user_id; at = Date.now(); if (persist) set(UID, uid);
    return { db, uid, info };
  }
  async function drop() { try { await db?.auth.signOut({ scope: "local" }); } catch (_) {} at = 0; uid = null; set(UID, null); }
  /** Próba połączenia przed zapisaniem adresu w konfiguracji. */
  async function test(url, publishable) {
    const c = new AbortController(), t = setTimeout(() => c.abort(), 8000);
    try {
      const r = await fetch(url + "/functions/v1/most-logowania", { method: "POST", signal: c.signal, headers: { apikey: publishable, Authorization: "Bearer " + publishable, "Content-Type": "application/json" }, body: "{}" });
      const b = await r.json().catch(() => ({}));
      if (r.status === 401 && b.error === "Brak zalogowania") return null;   // most działa i słusznie odrzuca puste logowanie
      if (r.status === 503) return b.error || "Serwer działa, ale most logowania nie jest skonfigurowany.";
      if (r.status === 404) return "Serwer odpowiada, ale nie ma funkcji most-logowania (pakiet 03_SERVER starszy niż RC 1.4).";
      return "Serwer odpowiedział: HTTP " + r.status + ". Sprawdź klucz publiczny.";
    } catch (_) { return "Nie można połączyć się z serwerem. Sprawdź adres, sieć i certyfikat HTTPS."; } finally { clearTimeout(t); }
  }
  return { connect, drop, test };
})();
// Okno pytania – zastępuje window.prompt, którego programy Windows (Electron) nie obsługują.
window.pytaj = (text, value = "") => new Promise(done => {
  const d = document.createElement("div"); d.className = "pytaj";
  d.style.cssText = "position:fixed;inset:0;background:#000a;display:grid;place-items:center;z-index:99;padding:16px";
  d.innerHTML = '<form class="card" style="width:min(460px,100%)"><p style="white-space:pre-wrap;margin-top:0"></p><input><div class="row" style="margin-top:14px"><button class="btn" type="submit">OK</button><button class="btn sec" type="button">Anuluj</button></div></form>';
  const f = d.firstChild, i = f.querySelector("input"); f.querySelector("p").textContent = text; i.value = value;
  const end = v => { d.remove(); done(v); };
  f.onsubmit = e => { e.preventDefault(); end(i.value); }; f.querySelector("button[type=button]").onclick = () => end(null);
  d.onkeydown = e => { if (e.key === "Escape") end(null); };
  document.body.appendChild(d); i.focus(); i.select();
});
