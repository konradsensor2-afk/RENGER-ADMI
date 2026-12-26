// RENGER Serwer dla Windows. Jeden program: baza, logowanie, pliki, powiadomienia, poczta, kopie. Bez Linuksa, Dockera i chmury.
// Tryb „komputer” – tylko ten komputer (127.0.0.1). Tryb „siec” – dodatkowo HTTPS w sieci firmy z własnym certyfikatem.
import fs from "node:fs";
import http from "node:http";
import https from "node:https";
import path from "node:path";
import { createHash, randomBytes, timingSafeEqual } from "node:crypto";
import { createClient } from "@supabase/supabase-js";
import { Baza } from "./baza.mjs";
import { rest, opisBledu } from "./rest.mjs";
import { DOMENA, START_HASLO, START_LOGIN, Konta, krotki, loginOk, pelny } from "./konta.mjs";
import { Pliki } from "./pliki.mjs";
import { NaZywo } from "./nazywo.mjs";
import { rozpakuj } from "./pusta.mjs";
import * as Testowe from "./testowe.mjs";
import * as Kopie from "./kopie.mjs";
import * as Poczta from "./poczta.mjs";
import { PORT_LOKALNY, PORT_SIEC, PORT_UDP, adresy, certyfikat, kodSerwera, odcisk, oglaszaj } from "./siec.mjs";

const sha = t => createHash("sha256").update(t).digest("hex"), rowne = (a, b) => { const x = Buffer.from(String(a)), y = Buffer.from(String(b)); return x.length === y.length && timingSafeEqual(x, y); };
const AK = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789", nowyKodOdz = () => [...randomBytes(20)].map(x => AK[x & 31]).join("").match(/.{4}/g).join("-"), czystyKod = k => String(k || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
const MAX = 26 * 1024 * 1024;
export { Baza, Testowe, Kopie, kodSerwera, odcisk, krotki, pelny, DOMENA };

export class Silnik {
  /** zasoby: folder z migracjami i funkcjami; szyfr: { zamknij(tekst)→base64, otworz(base64)→tekst } (na Windows: DPAPI konta użytkownika) */
  constructor({ dir, zasoby, szyfr, wersja = "", dziennik = () => {}, porty = {} }) {
    Object.assign(this, { dir, zasoby, szyfr, wersja, log: dziennik }); this.porty = { lokalny: PORT_LOKALNY, siec: PORT_SIEC, udp: PORT_UDP, ...porty };
    this.plikUst = path.join(dir, "serwer.json"); this.plikSek = path.join(dir, "sekrety.dat"); this.plikKlucz = path.join(dir, "start.dat"); this.timery = []; this.skrzynkiStan = {};
  }
  // ---------- ustawienia i sekrety ----------
  zapiszUst() { const t = this.plikUst + ".tmp"; fs.writeFileSync(t, JSON.stringify(this.ust, null, 2)); fs.renameSync(t, this.plikUst); }
  zapiszSek() { const t = this.plikSek + ".tmp"; fs.writeFileSync(t, this.szyfr.zamknij(JSON.stringify(this.sek)), { mode: 0o600 }); fs.renameSync(t, this.plikSek); }
  async start({ tryb } = {}) {
    fs.mkdirSync(this.dir, { recursive: true });
    this.ust = { tryb: "komputer", nazwa: "RENGER Serwer", utworzono: new Date().toISOString(), ...(fs.existsSync(this.plikUst) ? JSON.parse(fs.readFileSync(this.plikUst, "utf8")) : {}) }; if (tryb) this.ust.tryb = tryb;
    try { this.sek = JSON.parse(this.szyfr.otworz(fs.readFileSync(this.plikSek, "utf8"))); } catch (e) { if (fs.existsSync(this.plikSek)) { fs.renameSync(this.plikSek, this.plikSek + ".stare"); this.log("Nie odczytano sekretów – tworzę nowe (hasła poczty trzeba wpisać ponownie)"); } this.sek = null; }
    if (!this.sek) this.sek = { jwt: randomBytes(48).toString("base64"), serwis: "renger_serwis_" + randomBytes(32).toString("base64url"), publiczny: "renger_pub_" + randomBytes(18).toString("base64url"), poczta: {}, ...certyfikat() };
    this.zapiszSek(); this.zapiszUst();
    await this.otworzBaze(); await this.sluchaj(); this.funkcje = this.wczytajFunkcje(); await this.kluczStartowy(); this.harmonogram(); this.log("Serwer działa (" + this.ust.tryb + ")"); return this;
  }
  folderKopii() { return this.ust.kopie?.folder || path.join(this.dir, "kopie"); }
  async otworzBaze(kopia = null) {
    const m = path.join(this.zasoby, "migracje"), dane = path.join(this.dir, "baza");
    const opt = { dir: dane, schemat: fs.readFileSync(path.join(this.zasoby, "schemat.sql"), "utf8"), migracje: fs.readdirSync(m).filter(x => x.endsWith(".sql")).sort().map(nazwa => ({ nazwa, sql: fs.readFileSync(path.join(m, nazwa), "utf8") })) };
    // Bez PG_VERSION nie było jeszcze żadnych danych (pierwszy start został przerwany): odkładamy resztki i zaczynamy od gotowej, pustej bazy
    const mialem = fs.existsSync(path.join(dane, "PG_VERSION")), wzor = path.join(this.zasoby, "pusta.tar.gz");
    if (!mialem && fs.existsSync(dane)) { if (fs.readdirSync(dane).length) { this.log("Niedokończona baza – odkładam i zaczynam od nowa"); fs.renameSync(dane, dane + "-niedokonczona-" + Kopie.znak()); } else fs.rmdirSync(dane); }
    if (!mialem && !kopia && fs.existsSync(wzor)) rozpakuj(wzor, dane);
    try { this.baza = await Baza.otworz({ ...opt, kopia }); }
    catch (e) {
      // Za mało pamięci to nie uszkodzona baza: niczego nie odkładamy i mówimy wprost
      if (/allocation failed|out of memory|could not allocate|memory access out of bounds/i.test(e.message)) { this.log("Brak pamięci: " + (e.stack || e)); throw new Error("Na tym komputerze brakuje pamięci dla serwera. Dane są bezpieczne. Zamknij inne programy i spróbuj ponownie."); }
      if (!mialem || kopia) throw e;
      // Uszkodzona baza (np. brak prądu): nic nie kasujemy, odkładamy ją i wracamy do najnowszej kopii
      const odl = dane + "-uszkodzona-" + Kopie.znak(); this.log("Baza nie otwiera się: " + e.message); fs.renameSync(dane, odl);
      for (const k of [this.folderKopii(), path.join(this.dir, "kopie")].flatMap(f => Kopie.lista(f).map(x => ({ ...x, f }))).sort((a, b) => b.nazwa.localeCompare(a.nazwa))) {
        try { this.baza = await Baza.otworz({ ...opt, kopia: fs.readFileSync(path.join(k.f, k.nazwa)) }); this.ust.przywrocono = { kiedy: new Date().toISOString(), z: k.nazwa, odlozono: path.basename(odl) }; this.zapiszUst(); this.log("Przywrócono z kopii " + k.nazwa); break; } catch (e2) { this.log("Kopia " + k.nazwa + ": " + e2.message); fs.rmSync(dane, { recursive: true, force: true }); } }
      if (!this.baza) { fs.renameSync(odl, dane); throw new Error("Baza jest uszkodzona, a nie ma działającej kopii. Dane zostały w folderze " + dane); }
    }
    this.konta = new Konta(this.baza, Buffer.from(this.sek.jwt, "base64")); this.pliki = new Pliki(this.baza, path.join(this.dir, "pliki"), this.konta); this.nazywo = new NaZywo(this.baza, this.konta); await this.nazywo.start();
    // Obowiązkowe ustawienia tego serwera
    await this.baza.q("insert into public.sk_settings(key,scope,value) values ('server.dane','system',$1) on conflict (key) do nothing", [JSON.stringify({ url: "lokalny", publishable: "lokalny" })]);
  }
  // ---------- pierwsza konfiguracja bez hasła ----------
  async kluczStartowy() {
    const otwarta = (await this.baza.q("select 1 from public.sk_setup_keys where finished_at is not null")).length === 0;
    if (!otwarta) { fs.rmSync(this.plikKlucz, { force: true }); this.klucz = null; return; }
    try { this.klucz = this.szyfr.otworz(fs.readFileSync(this.plikKlucz, "utf8")); } catch { this.klucz = null; }
    if (!/^[0-9a-f]{64}$/.test(this.klucz || "")) { this.klucz = randomBytes(32).toString("hex"); fs.writeFileSync(this.plikKlucz, this.szyfr.zamknij(this.klucz), { mode: 0o600 }); }
    await this.baza.q("insert into public.sk_setup_keys(key_hash, expires_at) values ($1, '2100-01-01') on conflict do nothing", [sha(this.klucz)]);
  }
  /** Każda nowa instalacja dostaje gotowe konto superadmin i od razu zamkniętą konfigurację. Istniejących Super Administratorów nie ruszamy. */
  async kontoStartowe() {
    if (!this.klucz || (await this.baza.q("select 1 from public.sk_profiles where role='super_admin' limit 1")).length) return false;
    const h = sha(this.klucz), email = START_LOGIN + DOMENA;
    if ((await this.baza.q("select 1 from public.sk_profiles where email=$1", [email])).length) return false;
    await this.baza.q("select public.sk_setup_add($1,$2,'super_admin','Super Administrator','{}')", [h, email]); const id = await this.konta.utworz({ email, password: START_HASLO });
    await this.baza.q("select public.sk_account_mark_managed($1)", [id]); await this.baza.q("update public.sk_profiles set is_active=true where id=$1 and not is_active", [id]);
    await this.baza.q("select public.sk_setup_finish($1)", [h]); await this.kluczStartowy(); this.ust.kontoStartowe = id; this.zapiszUst(); this.log("Założono konto startowe " + START_LOGIN); return true;
  }
  /** Czy konto startowe czeka jeszcze na pierwsze logowanie (brak 2FA)? Wtedy programy na tym komputerze podpowiadają login i hasło. */
  async startoweCzeka() { const id = this.ust.kontoStartowe; return !!id && (await this.baza.q("select 1 from auth.users u where u.id=$1 and not exists (select 1 from auth.mfa_factors f where f.user_id=u.id and f.status='verified')", [id])).length > 0; }
  // ---------- nasłuch ----------
  async sluchaj() {
    const obsl = lokalny => (q, r) => this.zadanie(q, r, lokalny).catch(e => { this.log("Błąd: " + (e.stack || e)); if (!r.headersSent) this.odp(q, r, 500, { message: "Błąd serwera RENGER", error: "Błąd serwera RENGER" }); });
    const ws = lokalny => (q, s, h) => { s.on("error", () => {}); if (!q.url.startsWith("/realtime/v1/websocket") || (lokalny && !this.hostOk(q))) return s.destroy(); this.nazywo.polacz(q, s, h); };
    const nasluch = (srv, port, host) => new Promise((ok, zle) => { srv.once("error", zle); srv.listen(port, host, () => { srv.off("error", zle); ok(srv.address().port); }); });
    this.http = http.createServer(obsl(true)); this.http.on("upgrade", ws(true)); this.portLokalny = await nasluch(this.http, this.porty.lokalny, "127.0.0.1").catch(e => { if (e.code === "EADDRINUSE") return nasluch(this.http, 0, "127.0.0.1"); throw e; });
    this.baza_url = "http://127.0.0.1:" + this.portLokalny; this.odcisk = odcisk(this.sek.cert); this.kod = kodSerwera(this.odcisk);
    if (this.ust.tryb === "siec") await this.wlaczSiec(obsl(false), ws(false), nasluch);
    this.nasluchy = { obsl, ws, nasluch };
  }
  async wlaczSiec(o, w, nasluch) {
    this.https = https.createServer({ key: this.sek.klucz, cert: this.sek.cert, minVersion: "TLSv1.2" }, o); this.https.on("upgrade", w); this.https.on("tlsClientError", () => {});
    this.portSiec = await nasluch(this.https, this.porty.siec, "0.0.0.0"); this.stopUdp = oglaszaj(() => ({ nazwa: this.ust.nazwa, port: this.portSiec }), this.porty.udp);
  }
  async wylaczSiec() { this.stopUdp?.(); this.stopUdp = null; if (this.https) { this.https.closeAllConnections?.(); await new Promise(r => this.https.close(r)); this.https = null; this.portSiec = null; } }
  hostOk(q) { return /^(127\.0\.0\.1|localhost)(:\d+)?$/.test(q.headers.host || ""); }
  naglowki(q) { const o = q.headers.origin; return { "Access-Control-Allow-Origin": o && (o === "null" || o.startsWith("file://")) ? o : "null", "Access-Control-Allow-Headers": q.headers["access-control-request-headers"] || "authorization, apikey, content-type, x-client-info, prefer", "Access-Control-Allow-Methods": "GET, POST, PUT, PATCH, DELETE, HEAD, OPTIONS", "Access-Control-Expose-Headers": "Content-Range", "Access-Control-Max-Age": "600", Vary: "Origin", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" }; }
  odp(q, r, status, tresc, h = {}) { const t = tresc == null ? "" : typeof tresc === "string" ? tresc : JSON.stringify(tresc); r.writeHead(status, { ...this.naglowki(q), ...(t ? { "Content-Type": "application/json; charset=utf-8" } : {}), ...h }); r.end(q.method === "HEAD" ? "" : t); }
  async zadanie(q, r, lokalny) {
    if (lokalny && !this.hostOk(q)) return this.odp(q, r, 403, { message: "Niedozwolony adres" });
    if (q.method === "OPTIONS") return this.odp(q, r, 204, null);
    const url = new URL(q.url, "http://renger"), p = url.pathname;
    if (p === "/renger/info") return this.odp(q, r, 200, { renger: 1, nazwa: this.ust.nazwa, klucz: this.sek.publiczny, wersja: this.wersja });
    if (!rowne(q.headers.apikey || url.searchParams.get("apikey") || "", this.sek.publiczny) && !p.startsWith("/storage/v1/object/sign/")) { if (!rowne(q.headers.apikey || "", this.sek.serwis)) return this.odp(q, r, 401, { message: "Nieznany program", error: "Nieznany program" }); }
    const cz = []; let n = 0; for await (const c of q) { n += c.length; if (n > MAX) { this.odp(q, r, 413, { message: "Za duże dane" }, { Connection: "close" }); q.destroy(); return; } cz.push(c); }
    const req = { url, metoda: q.method, naglowki: q.headers, tresc: Buffer.concat(cz) }, tok = (q.headers.authorization || "").replace(/^Bearer\s+/i, ""), ip = q.socket.remoteAddress || "";
    const serwis = lokalny && rowne(tok, this.sek.serwis), kto = serwis ? { role: "service_role" } : tok && !rowne(tok, this.sek.publiczny) ? await this.konta.kto(tok) : null;
    const nieważny = tok.split(".").length === 3 && !kto;
    if (p.startsWith("/auth/v1/")) {
      try { let b = {}; if (req.tresc.length) b = JSON.parse(req.tresc.toString("utf8")); const w = await this.konta.obsluz(p.slice(9), q.method, b, serwis ? null : kto, serwis, ip, url); return this.odp(q, r, w == null ? 204 : 200, w); }
      catch (e) { if (!e.auth) { if (e instanceof SyntaxError) return this.odp(q, r, 400, { msg: "Nieprawidłowe dane" }); throw e; } return this.odp(q, r, e.status, { code: e.status, error_code: e.error_code, msg: e.message }); }
    }
    if (nieważny) return this.odp(q, r, 401, { code: "PGRST301", message: "JWT expired", error: "Zaloguj się ponownie" });
    if (p.startsWith("/rest/v1/")) {
      try { const w = await rest(this.baza, kto, req); this.zmiany ||= !["GET", "HEAD"].includes(q.method); return this.odp(q, r, w.status, w.tresc, w.naglowki); }
      catch (e) { const [s, b] = opisBledu(e, kto); if (s === 500) this.log("REST " + p + ": " + (e.stack || e)); return this.odp(q, r, s, b); }
    }
    if (p.startsWith("/storage/v1/")) {
      try { const w = await this.pliki.obsluz(req, kto); if (!w?.plik) { this.zmiany = true; return this.odp(q, r, 200, w); }
        r.writeHead(200, { ...this.naglowki(q), "Content-Type": w.typ, "Content-Length": fs.statSync(w.plik).size, "Content-Disposition": "inline; filename*=UTF-8''" + encodeURIComponent(w.nazwa) }); return fs.createReadStream(w.plik).on("error", () => r.destroy()).pipe(r); }
      catch (e) { if (!e.plik) throw e; return this.odp(q, r, e.status, { statusCode: String(e.status), error: e.error, message: e.message }); }
    }
    if (p.startsWith("/functions/v1/")) return this.funkcja(p.slice(14).split("/")[0], q, r, req, kto, tok, lokalny);
    return this.odp(q, r, 404, { message: "Nie ma takiej strony" });
  }
  // ---------- funkcje serwera ----------
  /** Te same funkcje co na Supabase (admin-konta itd.), uruchamiane w tym programie. Klucz serwisowy nie wychodzi poza 127.0.0.1. */
  wczytajFunkcje() {
    const w = {}; globalThis.__rengerDeno = n => ({ serve: f => { w[n] = f; }, env: { get: k => ({ SUPABASE_URL: this.baza_url, SUPABASE_ANON_KEY: this.sek.publiczny, SUPABASE_SERVICE_ROLE_KEY: this.sek.serwis })[k] } });
    const f = path.join(this.zasoby, "funkcje"), req = this.wczytaj || (x => import(x)); for (const n of fs.readdirSync(f).filter(x => x.endsWith(".cjs"))) req(path.join(f, n)); return w;
  }
  async funkcja(n, q, r, req, kto, tok, lokalny) {
    if (n === "serwer-lokalny") { try { return this.odp(q, r, 200, await this.panel(req, kto, lokalny)); } catch (e) { return this.odp(q, r, e.status || (e.code === "42501" ? 403 : 400), { error: e.message }); } }
    if (n === "mail-intake") { try { await this.wymagajAdmina(kto); const b = JSON.parse(req.tresc.toString() || "{}"); return this.odp(q, r, 200, b.action === "run" ? await this.odbierzPoczte() : await this.testSkrzynek()); } catch (e) { return this.odp(q, r, 400, { error: e.message }); } }
    if (n === "admin-backup") { try { await this.wymagajAdmina(kto); const b = JSON.parse(req.tresc.toString() || "{}"); return this.odp(q, r, 200, b.action === "backup" ? { ok: true, plik: await this.kopia(true) } : { ok: true }); } catch (e) { return this.odp(q, r, 400, { error: e.message }); } }
    const f = this.funkcje[n]; if (!f || (n === "start-konfiguracji" && !lokalny)) return this.odp(q, r, 404, {});
    this.zmiany = true; const w = await f(new Request("http://renger" + q.url, { method: q.method, headers: { authorization: "Bearer " + tok, "content-type": q.headers["content-type"] || "application/json" }, ...(req.tresc.length ? { body: req.tresc } : {}) }));
    return this.odp(q, r, w.status, await w.text());
  }
  async wymagajAdmina(kto, krytyczne = false) { if (!kto?.sub) throw Object.assign(new Error("Zaloguj się jako Super Administrator"), { status: 401 }); await this.baza.jako(kto, t => t.query("select public.sk_require_admin($1)", [krytyczne])); }
  get admin() { return this._admin ||= createClient(this.baza_url, this.sek.serwis, { auth: { persistSession: false, autoRefreshToken: false } }); }

  /** Panel serwera w Konfiguracji serwera: miejsce zapisu, skrzynki, kopie, loginy, odzyskiwanie. */
  async panel(req, kto, lokalny) {
    let b; try { b = JSON.parse(req.tresc.toString("utf8") || "{}"); } catch { throw new Error("Nieprawidłowe dane"); }
    const a = String(b.action || "");
    if (a === "odzyskaj") { if (!lokalny) throw Object.assign(new Error("Odzyskiwanie działa tylko na komputerze, na którym jest serwer"), { status: 403 }); return this.odzyskaj(b); }
    const start = lokalny && this.klucz && rowne(String(b.key || ""), this.klucz), KRYT = ["haslo-konfiguracji", "kod-odzyskiwania", "przywroc", "kopia-ustaw", "login", "tryb", "skrzynka-zapisz"];
    if (!start) await this.wymagajAdmina(kto, KRYT.includes(a));
    if (!lokalny && ["przywroc", "tryb", "kopia-ustaw"].includes(a)) throw new Error("Tę zmianę zrób na komputerze, na którym jest serwer");
    const aud = (co, x = {}) => this.baza.q("insert into public.sk_audit_log(actor_id, actor_email, action, target_type, target_id, details) values ($1,$2,$3,'setting','serwer',$4)", [kto?.sub || null, kto?.email || null, co, JSON.stringify(x)]);
    switch (a) {
      case "stan": return this.stan(start);
      case "tryb": if (!["komputer", "siec"].includes(b.tryb)) throw new Error("Wybierz miejsce zapisu"); if (b.nazwa) this.ust.nazwa = String(b.nazwa).slice(0, 60);
        if (b.tryb === "siec" && !this.https) { const { obsl, ws, nasluch } = this.nasluchy; await this.wlaczSiec(obsl(false), ws(false), nasluch).catch(e => { throw new Error(e.code === "EADDRINUSE" ? "Port sieciowy jest zajęty przez inny program" : e.message); }); } if (b.tryb === "komputer") await this.wylaczSiec();
        this.ust.tryb = b.tryb; this.zapiszUst(); await aud("server.mode", { tryb: b.tryb }); return this.stan(start);
      case "skrzynka-test": { const s = Poczta.ustawienia(b), h = this.hasloSkrz(b.haslo, s); return { ok: true, ...(await Poczta.test(s, h)) }; }
      case "skrzynka-zapisz": { const s = Poczta.ustawienia(b), h = this.hasloSkrz(b.haslo, s), t = await Poczta.test(s, h); this.ust.skrzynki = [...(this.ust.skrzynki || []).filter(x => x.user !== s.user), s]; this.sek.poczta[s.user] = h; this.zapiszSek(); this.zapiszUst(); await aud("mail.box_added", { user: s.user }); return { ok: true, ...t, stan: await this.stan(start) }; }
      case "skrzynka-usun": this.ust.skrzynki = (this.ust.skrzynki || []).filter(x => x.user !== b.user); delete this.sek.poczta[b.user]; delete this.skrzynkiStan[b.user]; if (this.ust.kopie?.poczta === b.user) this.ust.kopie.poczta = null; this.zapiszSek(); this.zapiszUst(); await aud("mail.box_removed", { user: b.user }); return this.stan(start);
      case "nadawca-dodaj": { const x = String(b.adres || "").trim().toLowerCase(); if (!/^[^@\s]*@[a-z0-9.-]+\.[a-z]{2,}$/.test(x)) throw new Error("Wpisz e-mail nadawcy albo @domena");
        await this.baza.q("insert into public.sk_approved_senders(address, display_name, require_auth, added_by) values ($1,$2,true,$3) on conflict (address) do update set is_active=true, display_name=coalesce(excluded.display_name, public.sk_approved_senders.display_name)", [x, String(b.opis || "").slice(0, 80) || null, kto?.sub || null]); return this.stan(start); }
      case "nadawca-usun": await this.baza.q("delete from public.sk_approved_senders where id=$1", [b.id]); return this.stan(start);
      case "poczta-odbierz": return this.odbierzPoczte();
      case "kopia": return { ok: true, plik: await this.kopia(true), stan: await this.stan(start) };
      case "kopia-ustaw": { const k = { ...(this.ust.kopie || {}) };
        if (b.folder !== undefined) { if (b.folder && !path.isAbsolute(b.folder)) throw new Error("Wybierz folder na dysku"); if (b.folder) { fs.mkdirSync(b.folder, { recursive: true }); fs.accessSync(b.folder, fs.constants.W_OK); } k.folder = b.folder || null; }
        if (b.poczta !== undefined) { if (b.poczta) { if (!(this.ust.skrzynki || []).some(s => s.user === b.poczta)) throw new Error("Najpierw dodaj tę skrzynkę"); if (String(b.haslo || "").length < 10) throw new Error("Hasło do kopii: co najmniej 10 znaków. Zapisz je – bez niego kopii nie da się otworzyć."); this.sek.kopia = b.haslo; this.zapiszSek(); } k.poczta = b.poczta || null; }
        this.ust.kopie = k; this.zapiszUst(); await aud("backup.settings", { folder: k.folder, poczta: k.poczta }); return this.stan(start); }
      case "przywroc": return this.przywroc(b);
      case "login": { const e = pelny(b.login), u = String(b.user_id || ""); if (!loginOk(e)) throw new Error("Login: 3–40 znaków, litery, cyfry, kropka, myślnik"); const s = (await this.baza.q("select email from public.sk_profiles where id=$1", [u]))[0]; if (!s) throw new Error("Nie ma takiej osoby");
        await this.zmienLogin(u, e); await aud("account.login_changed", { z: krotki(s.email), na: krotki(e) }); return { ok: true, login: krotki(e) }; }
      case "haslo-konfiguracji": return this.zalozHaslo(b, start);
      case "kod-odzyskiwania": { const k = await this.nowyKod(kto.sub); await aud("account.recovery_code"); return { kod: k }; }
      default: throw new Error("Nieznana operacja");
    }
  }
  hasloSkrz(h, s) { h = String(h || ""); if (!h) h = this.sek.poczta[s.user] || ""; if (!h) throw new Error("Wpisz hasło do skrzynki"); return s.host === "imap.gmail.com" ? h.replace(/\s/g, "") : h; }
  async zmienLogin(u, e) { try { await this.baza.tx(async t => { await t.query("select set_config('sk.rpc','on',true)"); await t.query("update auth.users set email=$2, updated_at=now() where id=$1", [u, e]); await t.query("update public.sk_profiles set email=$2 where id=$1", [u, e]); }); } catch (x) { if (x.code === "23505") throw new Error("Ten login jest już zajęty"); throw x; } }
  async nowyKod(u) { const k = nowyKodOdz(); await this.baza.q("insert into renger.odzyskiwanie(user_id, skrot) values ($1,$2) on conflict (user_id) do update set skrot=excluded.skrot, utworzono=now()", [u, sha(czystyKod(k))]); return k; }
  sprawdzHaslo(h, e) { h = String(h || ""); if (h.length < 10 || h.length > 72 || !/\d/.test(h) || !/\p{L}/u.test(h)) throw new Error("Hasło: co najmniej 10 znaków, litery i cyfry"); const l = krotki(e).split("@")[0]; if (l.length >= 4 && h.toLowerCase().includes(l)) throw new Error("Hasło nie może zawierać loginu"); return h; }
  /** Koniec pierwszej konfiguracji: login i hasło właściciela + kod odzyskiwania. Od tej chwili wejście tylko po zalogowaniu. */
  async zalozHaslo(b, start) {
    if (!start) throw new Error("Hasło jest już założone. Zmienisz je w zakładce Bezpieczeństwo.");
    const e = pelny(b.login); if (!loginOk(e)) throw new Error("Login: 3–40 znaków, litery, cyfry, kropka, myślnik"); this.sprawdzHaslo(b.haslo, e);
    const h = sha(this.klucz); let u = (await this.baza.q("select id, role from public.sk_profiles where email=$1", [e]))[0];
    if (u && u.role !== "super_admin") throw new Error("Ten login ma już inną rolę. Wybierz inny login do konfiguracji.");
    if (!u) { await this.baza.q("select public.sk_setup_add($1,$2,'super_admin',$3,'{}')", [h, e, String(b.imie || "").trim() || null]); u = { id: await this.konta.utworz({ email: e, password: b.haslo }) }; await this.baza.q("select public.sk_account_mark_managed($1)", [u.id]); } else await this.konta.haslo(u.id, b.haslo);
    await this.baza.q("update public.sk_profiles set is_active=true where id=$1 and not is_active", [u.id]);
    const kod = await this.nowyKod(u.id); await this.baza.q("select public.sk_setup_finish($1)", [h]); await this.kluczStartowy(); this.kopia(true).catch(() => {}); return { ok: true, login: krotki(e), kod };
  }
  async odzyskaj(b) {
    const h = this.konta.hamulec("odzyskaj", 8, 10), k = czystyKod(b.kod), u = k.length === 20 ? (await this.baza.q("select o.user_id id, p.email, p.is_active a from renger.odzyskiwanie o join public.sk_profiles p on p.id=o.user_id where o.skrot=$1", [sha(k)]))[0] : null;
    if (!u) { h.zle(); throw Object.assign(new Error("Kod odzyskiwania jest nieprawidłowy"), { status: 403 }); } if (!u.a) throw new Error("To konto jest zablokowane. Odblokuje je inny Super Administrator.");
    if (!b.haslo) return { login: krotki(u.email) };
    const e = b.login ? pelny(b.login) : u.email; if (!loginOk(e)) throw new Error("Login: 3–40 znaków, litery, cyfry, kropka, myślnik"); this.sprawdzHaslo(b.haslo, e); if (e !== u.email) await this.zmienLogin(u.id, e);
    await this.konta.haslo(u.id, b.haslo); await this.baza.q("delete from auth.mfa_factors where user_id=$1", [u.id]); await this.baza.q("delete from auth.sessions where user_id=$1", [u.id]); const kod = await this.nowyKod(u.id); h.dobrze();
    await this.baza.q("insert into public.sk_audit_log(actor_id, actor_email, action, target_type, target_id) values ($1::uuid,$2,'account.recovered','user',$1::uuid::text)", [u.id, e]); await this.baza.q("select public.sk_notify_admins('security','Odzyskano dostęp do konta',$1,$2)", [krotki(e), u.id]); return { ok: true, login: krotki(e), kod };
  }
  // ---------- stan, poczta, kopie ----------
  async stan(start) {
    let wolne = null; try { const s = fs.statfsSync(this.dir); wolne = s.bavail * s.bsize; } catch {}
    const loc = Kopie.lista(this.folderKopii()), i = this.ust;
    return { konfiguracja: start ? "otwarta" : "zamknieta", tryb: i.tryb, nazwa: i.nazwa, folder: this.dir, wolne, wersja: this.wersja, przywrocono: i.przywrocono || null, adresy: this.portSiec ? adresy().map(x => x + ":" + this.portSiec) : [], kod: this.kod,
      skrzynki: (i.skrzynki || []).map(s => ({ user: s.user, host: s.host, ...(this.skrzynkiStan[s.user] || {}) })), nadawcy: await this.baza.q("select id, address adres, display_name opis, is_active from public.sk_approved_senders order by address"),
      kopie: { folder: this.folderKopii(), wlasny: !!i.kopie?.folder, ostatnia: loc[0] ? { nazwa: loc[0].nazwa, czas: new Date(loc[0].czas).toISOString(), rozmiar: loc[0].rozmiar } : null, ile: loc.length, poczta: i.kopie?.poczta || null, pocztaOstatnia: i.kopie?.pocztaOstatnia || null, blad: this.bladKopii || null } };
  }
  async testSkrzynek() { const l = this.ust.skrzynki || []; if (!l.length) throw new Error("Nie dodano jeszcze żadnej skrzynki"); let messages = 0, unseen = 0; for (const s of l) { const t = await Poczta.test(s, this.sek.poczta[s.user]); messages += t.wiadomosci; unseen += t.nieprzeczytane; } return { ok: true, mailbox: l.map(s => s.user).join(", "), messages, unseen, warning: null }; }
  async odbierzPoczte() {
    if (this.odbior) return this.odbior;
    return this.odbior = (async () => { const sum = { ok: true, processed: 0, accepted: 0, rejected: 0, duplicates: 0, needs_review: 0, errors: [], warning: "" }, nad = (await this.baza.q("select address from public.sk_approved_senders where is_active")).map(x => x.address);
      for (const s of this.ust.skrzynki || []) { try { const w = await Poczta.odbierz(this.admin, s, this.sek.poczta[s.user], nad); for (const k of ["processed", "accepted", "rejected", "duplicates", "needs_review"]) sum[k] += w[k]; sum.errors.push(...w.errors); if (w.warning) sum.warning = w.warning; if (w.processed) this.zmiany = true; this.skrzynkiStan[s.user] = { ostatnio: new Date().toISOString(), blad: w.errors[0] || null }; }
        catch (e) { sum.errors.push(s.user + ": " + e.message); this.skrzynkiStan[s.user] = { ...(this.skrzynkiStan[s.user] || {}), blad: e.message }; } } return sum; })().finally(() => { this.odbior = null; });
  }
  async kopia(recznie = false) {
    if (this.wKopii) return this.wKopii;
    return this.wKopii = (async () => { try { const d = await Kopie.zrzut(this.baza), f = Kopie.zapisz(this.folderKopii(), d); this.zmiany = false; await this.baza.q("insert into public.sk_backups(kind,storage_path,size_bytes,sha256) values ('dane',$1,$2,$3)", ["dysk:" + path.basename(f), d.length, sha(d)]); await this.baza.q("delete from public.sk_backups where storage_path like 'dysk:%' and created_at < now() - interval '60 days'"); if (this.ust.kopie?.folder) Kopie.lustro(path.join(this.dir, "pliki"), path.join(this.folderKopii(), "pliki"));
        const k = this.ust.kopie, dzis = new Date().toISOString().slice(0, 10); if (k?.poczta && this.sek.kopia && (recznie || k.pocztaOstatnia?.slice(0, 10) !== dzis)) { const s = this.ust.skrzynki.find(x => x.user === k.poczta); if (s) { await Poczta.wyslijKopie(s, this.sek.poczta[s.user], `renger-${Kopie.znak()}.renger-kopia`, Kopie.zaszyfruj(d, this.sek.kopia)); k.pocztaOstatnia = new Date().toISOString(); this.zapiszUst(); } }
        this.bladKopii = null; return path.basename(f); } catch (e) { this.bladKopii = e.message; this.log("Kopia: " + e.message); if (recznie) throw e; return null; } })().finally(() => { this.wKopii = null; });
  }
  /** Zastępuje bazę kopią. Dotychczasowa baza zostaje odłożona obok, nic nie jest kasowane. */
  async przywroc(b) {
    const f = String(b.plik || ""); if (!path.isAbsolute(f) || !fs.existsSync(f)) throw new Error("Wybierz plik kopii"); let d = fs.readFileSync(f); if (Kopie.zaszyfrowana(d)) d = Kopie.odszyfruj(d, b.haslo || ""); if (d[0] !== 0x1f || d[1] !== 0x8b) throw new Error("To nie jest kopia RENGER");
    await this.kopia(false); await this.nazywo.stop(); await this.baza.zamknij(); const dane = path.join(this.dir, "baza"), odl = dane + "-przed-przywroceniem-" + Date.now(); fs.renameSync(dane, odl);
    try { await this.otworzBaze(d); } catch (e) { fs.rmSync(dane, { recursive: true, force: true }); fs.renameSync(odl, dane); await this.otworzBaze(); throw new Error("Nie przywrócono – poprzednie dane działają dalej. " + e.message); }
    const pl = path.join(path.dirname(f), "pliki"); let zdjecia = 0; if (fs.existsSync(pl)) zdjecia = Kopie.lustro(pl, path.join(this.dir, "pliki")); await this.kluczStartowy(); this.zmiany = true; this.log("Przywrócono z " + f); return { ok: true, zdjecia, konfiguracja: this.klucz ? "otwarta" : "zamknieta" };
  }
  harmonogram() {
    const co = (ms, f) => { const t = setInterval(() => Promise.resolve().then(f).catch(e => this.log("Zadanie: " + e.message)), ms); t.unref?.(); this.timery.push(t); };
    co(60e3, () => this.ust.skrzynki?.length ? this.odbierzPoczte() : null); co(300e3, () => this.baza.q("select public.sk_run_command_jobs()")); co(3600e3, () => this.baza.q("update public.sk_awizacje set status='wygasla' where status='oczekujaca' and valid_to < now()"));
    co(3600e3, () => this.zmiany || Date.now() - (Kopie.lista(this.folderKopii())[0]?.czas || 0) > 20 * 3600e3 ? this.kopia() : null); co(24 * 3600e3, () => this.baza.q("select public.sk_purge_system_logs()")); if (this.baza.funkcje.has("sk_grafik_alerty")) co(120e3, () => this.baza.q("select public.sk_grafik_alerty()"));
  }
  async stop({ kopia = true } = {}) { this.timery.forEach(clearInterval); if (kopia && this.zmiany) await this.kopia().catch(() => {}); await this.wylaczSiec(); this.http?.closeAllConnections?.(); await new Promise(r => this.http ? this.http.close(r) : r()); await this.nazywo?.stop(); await this.baza?.zamknij(); this.log("Serwer zatrzymany"); }
}
