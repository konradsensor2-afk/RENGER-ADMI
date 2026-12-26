// Test serwera przez prawdziwą bibliotekę supabase-js (tę samą, której używają programy).
import { after, before, test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import https from "node:https";
import { createRequire } from "node:module";
import { createClient } from "@supabase/supabase-js";
import { WebSocket } from "ws";
globalThis.WebSocket ??= WebSocket;
const req = createRequire(import.meta.url), { Silnik, Testowe, odcisk, kodSerwera, Kopie } = req("../dist/silnik.cjs");
const { totp } = await import("../src/konta.mjs");
const szyfr = { zamknij: t => Buffer.from(t).toString("base64"), otworz: t => Buffer.from(t, "base64").toString() }, zasoby = path.join(import.meta.dirname, "../dist");
const dir = fs.mkdtempSync(path.join(os.tmpdir(), "renger-")); let s, url, pub, key; const log = [];
const nowy = () => new Silnik({ dir, zasoby, szyfr, wersja: "test", dziennik: x => log.push(x), porty: { lokalny: 0, siec: 0, udp: 0 } });
const klient = (o = {}) => createClient(url, pub, { auth: { persistSession: false, autoRefreshToken: false, ...o } });
const fn = async (c, n, body) => { const { data, error } = await c.functions.invoke(n, { body }); return error ? { error: (await error.context.json()).error, status: error.context.status } : data; };
const start = (action, x = {}) => fn(klient(), "start-konfiguracji", { key, action, ...x }), panel = (action, x = {}, c = klient()) => fn(c, "serwer-lokalny", { action, ...x });
let admin, sekret;
before(async () => { s = nowy(); s.wczytaj = req; await s.start(); url = s.baza_url; pub = s.sek.publiczny; key = s.klucz; });
after(async () => { await s.stop(); fs.rmSync(dir, { recursive: true, force: true }); });

test("konfiguracja otwiera się bez hasła, dodaje ludzi po loginie", async () => {
  const st = await panel("stan", { key }); assert.equal(st.konfiguracja, "otwarta"); assert.equal(st.tryb, "komputer");
  for (const [email, role, full_name] of [["adam.nowak@renger.local", "komendant", "Adam Testowy"], ["ochrona1@renger.local", "ochrona", "Jan Ochrona"], ["ochrona2@renger.local", "ochrona", null], ["patrol1@renger.local", "patrol", null]]) assert.equal((await start("add", { email, role, full_name, password: "Dobre-haslo-77", apps: [] })).ok, true);
  assert.equal((await start("state")).people.length, 4);
  assert.match((await start("add", { email: "ochrona1@renger.local", role: "ochrona", password: "Dobre-haslo-77" })).error, /już istnieje/);
});
test("bez klucza startowego nie da się nic zmienić", async () => {
  assert.equal((await panel("stan")).status, 401); assert.equal((await fn(klient(), "start-konfiguracji", { key: "0".repeat(64), action: "state" })).status, 403);
  assert.ok((await klient().from("sk_profiles").select("*")).data?.length !== 4); assert.ok((await klient().rpc("sk_setup_state", { p_hash: "x" })).error);
});
test("założenie loginu i hasła zamyka konfigurację i daje kod odzyskiwania", async () => {
  assert.match((await panel("haslo-konfiguracji", { key, login: "Konrad", haslo: "krotkie1" })).error, /10 znaków/);
  const w = await panel("haslo-konfiguracji", { key, login: "Konrad", haslo: "Moje-haslo-2026", imie: "Konrad T" }); assert.equal(w.login, "konrad"); assert.match(w.kod, /^([A-Z0-9]{4}-){4}[A-Z0-9]{4}$/); admin = { kod: w.kod };
  assert.equal((await panel("stan", { key })).status, 401); assert.equal((await start("state")).status, 403);
});
test("logowanie: login, złe hasło, 2FA Super Administratora", async () => {
  const c = klient(); assert.ok((await c.auth.signInWithPassword({ email: "konrad@renger.local", password: "zle-haslo-11" })).error);
  const { data, error } = await c.auth.signInWithPassword({ email: "konrad@renger.local", password: "Moje-haslo-2026" }); assert.equal(error, null); assert.ok(data.session.access_token);
  assert.equal((await panel("stan", {}, c)).status, 403, "bez 2FA brak dostępu");
  const e = await c.auth.mfa.enroll({ factorType: "totp", friendlyName: "t" }); assert.equal(e.error, null); assert.match(e.data.totp.qr_code, /^data:image\/svg/); sekret = e.data.totp.secret;
  const kod = () => totp(sekret, Math.floor(Date.now() / 30000)); let ch = await c.auth.mfa.challenge({ factorId: e.data.id });
  assert.ok((await c.auth.mfa.verify({ factorId: e.data.id, challengeId: ch.data.id, code: "000000" })).error);
  const v = await c.auth.mfa.verify({ factorId: e.data.id, challengeId: ch.data.id, code: kod() }); assert.equal(v.error, null);
  assert.equal((await c.auth.mfa.getAuthenticatorAssuranceLevel()).data.currentLevel, "aal2"); assert.equal((await panel("stan", {}, c)).konfiguracja, "zamknieta");
  ch = await c.auth.mfa.challenge({ factorId: e.data.id }); assert.match((await c.auth.mfa.verify({ factorId: e.data.id, challengeId: ch.data.id, code: kod() })).error.message, /już użyty/);
  admin.c = c; assert.equal((await c.rpc("sk_whoami")).data.role, "super_admin"); assert.equal((await c.auth.mfa.listFactors()).data.totp.length, 1);
});
test("zgadywanie hasła jest blokowane", async () => { const c = klient(); let m; for (let i = 0; i < 8; i++) m = (await c.auth.signInWithPassword({ email: "patrol1@renger.local", password: "zle" + i })).error.message; assert.match(m, /Za dużo prób/); });
test("ochrona: awizacje, filtry, powiązania, brak dostępu do cudzych spraw", async () => {
  const c = klient(), k = klient(); await c.auth.signInWithPassword({ email: "ochrona1@renger.local", password: "Dobre-haslo-77" }); await k.auth.signInWithPassword({ email: "adam.nowak@renger.local", password: "Dobre-haslo-77" });
  const row = { client_uuid: crypto.randomUUID(), kind: "dostawa", company: "Firma, \"Ź\" (test)", plates: ["KR1234A", "SK 55555"], persons: [{ name: "Jan Kowalski", pass: "7" }], valid_from: new Date(Date.now() - 36e5).toISOString(), valid_to: new Date(Date.now() + 36e5).toISOString() };
  let r = await c.from("sk_awizacje").insert(row).select().single(); assert.equal(r.error, null); assert.equal(r.data.company, row.company);
  r = await c.from("sk_awizacje").upsert(row, { onConflict: "client_uuid", ignoreDuplicates: true }); assert.equal(r.error, null);
  r = await c.from("sk_awizacje").select("*, sk_email_inbox!sk_awizacje_email_id_fkey(sender, attachments)").order("valid_from", { ascending: false }).limit(10); assert.equal(r.error, null); assert.equal(r.data.length, 1); assert.equal(r.data[0].sk_email_inbox, null);
  assert.equal((await c.from("sk_awizacje").select("id").in("company", [row.company, "x"])).data.length, 1); assert.equal((await c.from("sk_awizacje").select("id").not("status", "in", "(oczekujaca,wygasla)")).data.length, 0);
  assert.equal((await c.rpc("sk_check_plate", { p_plate: "kr1234a" })).data.length, 1); assert.equal((await c.from("sk_awizacje").select("*").eq("id", crypto.randomUUID()).maybeSingle()).data, null);
  assert.match((await c.from("sk_awizacje").select("nie_ma")).error.message, /Nieznana kolumna/); assert.ok((await c.from("sk_awizacje; drop table x").select("*")).error); assert.equal((await c.from("sk_audit_log").select("*")).data?.length ?? 0, 0);
  assert.ok((await c.rpc("sk_admin_set_apps", { p_user: r.data[0].id, p_apps: [] })).error); assert.ok((await c.from("sk_profiles").update({ role: "super_admin" }).eq("email", "ochrona1@renger.local")).error || (await c.rpc("sk_whoami")).data.role === "ochrona");
  assert.equal((await c.from("sk_patrols").select("*, sk_profiles(full_name,email), sk_routes(name), sk_scans(count)")).error, null); assert.equal((await c.from("sk_procedures").select("*, sk_procedure_versions(*)").order("title")).error, null);
  const o = await k.rpc("sk_site_save", { p_id: null, p_name: "Zakład", p_address: "ul. 1", p_note: null }); assert.equal(o.error, null); assert.ok((await k.rpc("sk_crew_view")).data.sites.length === 1);
});
test("na żywo: nowa awizacja dociera, obcych danych nie widać", async () => {
  const c = klient(), p = klient(); await c.auth.signInWithPassword({ email: "ochrona1@renger.local", password: "Dobre-haslo-77" }); await p.auth.signInWithPassword({ email: "ochrona2@renger.local", password: "Dobre-haslo-77" });
  const mam = []; await new Promise((ok, zle) => { const t = setTimeout(() => zle(new Error("brak połączenia na żywo")), 8000); c.channel("t").on("postgres_changes", { event: "INSERT", schema: "public", table: "sk_awizacje" }, x => mam.push(x.new.company)).on("postgres_changes", { event: "INSERT", schema: "public", table: "sk_notifications" }, x => mam.push("N:" + x.new.title)).subscribe(z => { if (z === "SUBSCRIBED") { clearTimeout(t); ok(); } }); });
  const e = await p.from("sk_awizacje").insert({ client_uuid: crypto.randomUUID(), kind: "osoba", company: "Na żywo", valid_from: new Date().toISOString(), valid_to: new Date(Date.now() + 1e6).toISOString() }); assert.equal(e.error, null);
  await s.baza.q("select public.sk_notify_admins('security','Tylko dla admina','x')"); await new Promise(r => setTimeout(r, 700)); assert.deepEqual(mam, ["Na żywo"]); await c.removeAllChannels();
});
test("pliki: własny katalog, cudzy zabroniony, link czasowy, typ pliku", async () => {
  const c = klient(), d = klient(); const { data: { user } } = await c.auth.signInWithPassword({ email: "ochrona1@renger.local", password: "Dobre-haslo-77" }); await d.auth.signInWithPassword({ email: "ochrona2@renger.local", password: "Dobre-haslo-77" });
  const b = new Blob([Buffer.from([255, 216, 255, 1, 2, 3])], { type: "image/jpeg" }), n = user.id + "/test/zdjęcie ż.jpg", q = user.id + "/test/a.jpg";
  assert.equal((await c.storage.from("sk-files").upload(q, b, { contentType: "image/jpeg" })).error, null); assert.ok((await c.storage.from("sk-files").upload(q, b, { contentType: "image/jpeg" })).error); assert.equal((await c.storage.from("sk-files").upload(q, b, { contentType: "image/jpeg", upsert: true })).error, null);
  assert.ok((await d.storage.from("sk-files").upload(user.id + "/x.jpg", b, { contentType: "image/jpeg" })).error); assert.ok((await c.storage.from("sk-files").upload(user.id + "/x.exe", new Blob(["MZ"]), { contentType: "application/x-msdownload" })).error); assert.ok((await c.storage.from("sk-files").upload(user.id + "/../../x.jpg", b, { contentType: "image/jpeg" })).error);
  const l = await c.storage.from("sk-files").createSignedUrl(q, 60); assert.equal(l.error, null); const r = await fetch(l.data.signedUrl); assert.equal(r.headers.get("content-type"), "image/jpeg"); assert.equal((await r.arrayBuffer()).byteLength, 6); assert.notEqual((await fetch(l.data.signedUrl.slice(0, -4) + "aaaa")).status, 200);
  assert.equal((await c.storage.from("sk-files").download(q)).data.size, 6);
});
test("nowe hasło, zmiana loginu i kod jednorazowy od administratora", async () => {
  const u = (await admin.c.from("sk_profiles").select("id").eq("email", "ochrona2@renger.local").single()).data.id, stary = klient(); await stary.auth.signInWithPassword({ email: "ochrona2@renger.local", password: "Dobre-haslo-77" });
  assert.equal((await fn(admin.c, "admin-konta", { action: "password", user_id: u, password: "Nowe-haslo-99" })).ok, true); assert.ok((await stary.from("sk_awizacje").select("id")).error, "stara sesja nie działa");
  assert.equal((await panel("login", { user_id: u, login: "Brama Główna" }, admin.c)).login, "brama.glowna"); await new Promise(r => setTimeout(r, 1100)); const c = klient(); assert.equal((await c.auth.signInWithPassword({ email: "brama.glowna@renger.local", password: "Nowe-haslo-99" })).error, null); assert.equal((await c.rpc("sk_whoami")).data.role, "ochrona");
  const k = await fn(admin.c, "admin-konta", { action: "code", user_id: u }); assert.match(k.code, /^\d{8}$/); const o = klient(); assert.equal((await o.auth.verifyOtp({ email: "brama.glowna@renger.local", token: k.code, type: "email" })).error, null); assert.ok((await klient().auth.verifyOtp({ email: "brama.glowna@renger.local", token: k.code, type: "email" })).error);
});
test("odświeżanie sesji i wykrycie kradzieży tokenu", async () => {
  const c = klient(); const { data } = await c.auth.signInWithPassword({ email: "ochrona1@renger.local", password: "Dobre-haslo-77" }); const n = await c.auth.refreshSession({ refresh_token: data.session.refresh_token }); assert.equal(n.error, null); assert.notEqual(n.data.session.refresh_token, data.session.refresh_token);
  await s.baza.q("update auth.refresh_tokens set used_at = now() - interval '5 minutes' where used_at is not null"); assert.ok((await klient().auth.refreshSession({ refresh_token: data.session.refresh_token })).error); assert.ok((await c.auth.refreshSession({ refresh_token: n.data.session.refresh_token })).error);
});
test("zapomniany login i hasło: kod odzyskiwania", async () => {
  assert.equal((await panel("odzyskaj", { kod: "AAAA-AAAA-AAAA-AAAA-AAAA" })).status, 403); assert.equal((await panel("odzyskaj", { kod: admin.kod.toLowerCase() })).login, "konrad");
  const w = await panel("odzyskaj", { kod: admin.kod, login: "szef", haslo: "Calkiem-nowe-55" }); assert.equal(w.login, "szef"); assert.notEqual(w.kod, admin.kod); assert.equal((await panel("odzyskaj", { kod: admin.kod })).status, 403);
  const c = klient(); assert.equal((await c.auth.signInWithPassword({ email: "szef@renger.local", password: "Calkiem-nowe-55" })).error, null); assert.equal((await c.auth.mfa.listFactors()).data.totp.length, 0); assert.ok((await admin.c.from("sk_audit_log").select("id")).error);
  const e = await c.auth.mfa.enroll({ factorType: "totp" }), ch = await c.auth.mfa.challenge({ factorId: e.data.id }); assert.equal((await c.auth.mfa.verify({ factorId: e.data.id, challengeId: ch.data.id, code: totp(e.data.totp.secret, Math.floor(Date.now() / 30000)) })).error, null); admin.c = c;
});
test("serwer firmowy: HTTPS w sieci, kod serwera, konfiguracja startowa niedostępna z sieci", async () => {
  const st = await panel("tryb", { tryb: "siec" }, admin.c); assert.equal(st.tryb, "siec"); assert.match(st.kod, /^[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$/);
  const w = (p, m = "GET", b) => new Promise((ok, zle) => { const r = https.request({ host: "127.0.0.1", port: s.portSiec, path: p, method: m, rejectUnauthorized: false, headers: { apikey: pub, "content-type": "application/json" } }, x => { const c = x.socket.getPeerCertificate(); let t = ""; x.on("data", d => t += d).on("end", () => ok({ s: x.statusCode, t, kod: kodSerwera(Buffer.from(c.fingerprint256.replace(/:/g, ""), "hex").toString("base64")) })); }); r.on("error", zle); r.end(b); });
  const i = await w("/renger/info"); assert.equal(i.kod, st.kod); assert.equal(JSON.parse(i.t).klucz, pub); assert.equal((await w("/functions/v1/start-konfiguracji", "POST", "{}")).s, 404); assert.equal((await w("/functions/v1/serwer-lokalny", "POST", JSON.stringify({ action: "odzyskaj", kod: "x" }))).s, 403);
  assert.equal((await panel("tryb", { tryb: "komputer" }, admin.c)).tryb, "komputer"); assert.equal(s.https, null);
});
test("kopia, ponowne uruchomienie, przywrócenie i uszkodzona baza", async () => {
  const k = await panel("kopia", {}, admin.c); assert.match(k.plik, /^renger-/); const plik = path.join(dir, "kopie", k.plik), ile = (await s.baza.q("select count(*)::int n from sk_awizacje"))[0].n; assert.equal(ile, 2);
  const zas = Kopie.zaszyfruj(fs.readFileSync(plik), "Haslo-do-kopii"); fs.writeFileSync(path.join(dir, "x.renger-kopia"), zas); assert.throws(() => Kopie.odszyfruj(zas, "zle-haslo-123"));
  await s.baza.q("delete from public.sk_awizacje"); assert.match((await panel("przywroc", { plik: path.join(dir, "x.renger-kopia"), haslo: "zle-haslo-123" }, admin.c)).error, /nieprawidłowe/);
  assert.equal((await panel("przywroc", { plik: path.join(dir, "x.renger-kopia"), haslo: "Haslo-do-kopii" }, admin.c)).ok, true); assert.equal((await s.baza.q("select count(*)::int n from sk_awizacje"))[0].n, 2);
  await s.stop(); s = nowy(); s.wczytaj = req; await s.start(); url = s.baza_url; assert.equal(s.klucz, null); assert.equal((await s.baza.q("select count(*)::int n from sk_awizacje"))[0].n, 2); await s.stop({ kopia: false });
  for (const f of fs.readdirSync(path.join(dir, "baza", "global"))) fs.writeFileSync(path.join(dir, "baza", "global", f), "zepsute"); s = nowy(); s.wczytaj = req; await s.start(); url = s.baza_url; assert.ok(s.ust.przywrocono, log.join("\n")); assert.equal((await s.baza.q("select count(*)::int n from sk_awizacje"))[0].n, 2);
});
test("przerwany pierwszy start i brak pamięci nie udają uszkodzonej bazy", async () => {
  const d = fs.mkdtempSync(path.join(os.tmpdir(), "renger-p-")); fs.mkdirSync(path.join(d, "baza", "pg_wal"), { recursive: true }); fs.writeFileSync(path.join(d, "baza", "postgresql.conf"), "x");
  const x = new Silnik({ dir: d, zasoby, szyfr, dziennik: () => {}, porty: { lokalny: 0, siec: 0, udp: 0 } }); x.wczytaj = f => { delete req.cache[f]; return req(f); }; await x.start(); assert.ok(x.klucz); assert.equal(x.ust.przywrocono, undefined); assert.ok(fs.readdirSync(d).some(n => n.startsWith("baza-niedokonczona-")));
  assert.equal(await Testowe.daneTestowe(x), true); assert.equal(await Testowe.daneTestowe(x), false); assert.equal((await x.baza.q("select count(*)::int n from public.sk_awizacje"))[0].n, 3); assert.equal((await x.baza.q("select count(*)::int n from public.sk_post_members"))[0].n, 2);
  assert.deepEqual((await x.baza.q("select email, role from public.sk_profiles where role <> 'brak' order by email")).map(o => o.email.split("@")[0] + ":" + o.role), ["komendant:komendant", "ochrona:ochrona", "superadmin:super_admin"], "Patrol NFC nadaje dopiero osoba testująca");
  const kl = () => createClient(x.baza_url, x.sek.publiczny, { auth: { persistSession: false, autoRefreshToken: false } }), sa = kl(); assert.equal((await sa.auth.signInWithPassword({ email: "superadmin@renger.local", password: "superadmin123" })).error, null);
  const stan = () => sa.functions.invoke("serwer-lokalny", { body: { action: "stan" } }); assert.ok((await stan()).error, "bez kodu 2FA brak uprawnień");
  const f = (await sa.auth.mfa.listFactors()).data.totp[0], ch = await sa.auth.mfa.challenge({ factorId: f.id }), kod = req("../../desktop/totp.js")(x.sek.test2fa); assert.equal(kod, totp(x.sek.test2fa, Math.floor(Date.now() / 30000)));
  assert.equal((await sa.auth.mfa.verify({ factorId: f.id, challengeId: ch.data.id, code: kod })).error, null); assert.equal((await stan()).error, null);
  const dod = await sa.functions.invoke("admin-konta", { body: { action: "add", email: "patrol1@renger.local", role: "patrol", full_name: "Piotr Patrol", password: "Dobre-haslo-77", apps: [] } }); assert.equal(dod.error, null, "Super Admin nadaje Patrol NFC");
  assert.equal((await kl().auth.signInWithPassword({ email: "patrol1@renger.local", password: "Dobre-haslo-77" })).error, null);
  await x.stop(); fs.rmSync(d, { recursive: true, force: true });
});
test("konto startowe: superadmin w każdej nowej instalacji, z sieci dopiero po ustawieniu 2FA", async () => {
  const d = fs.mkdtempSync(path.join(os.tmpdir(), "renger-k-")), nowyS = () => { const x = new Silnik({ dir: d, zasoby, szyfr, dziennik: () => {}, porty: { lokalny: 0, siec: 0, udp: 0 } }); x.wczytaj = f => { delete req.cache[f]; return req(f); }; return x; };
  let x = nowyS(); await x.start({ tryb: "siec" }); assert.equal(await x.kontoStartowe(), true); assert.equal(x.klucz, null, "konfiguracja zamknięta"); assert.equal(await x.kontoStartowe(), false); assert.equal(await x.startoweCzeka(), true);
  const zal = ip => x.konta.zaloguj({ email: "superadmin", password: "superadmin123" }, ip); await assert.rejects(zal("192.168.1.20"), /na komputerze, na którym jest serwer/);
  const c = createClient(x.baza_url, x.sek.publiczny, { auth: { persistSession: false, autoRefreshToken: false } }); assert.equal((await c.auth.signInWithPassword({ email: "superadmin@renger.local", password: "superadmin123" })).error, null);
  const e = await c.auth.mfa.enroll({ factorType: "totp" }), ch = await c.auth.mfa.challenge({ factorId: e.data.id }); assert.equal((await c.auth.mfa.verify({ factorId: e.data.id, challengeId: ch.data.id, code: totp(e.data.totp.secret, Math.floor(Date.now() / 30000)) })).error, null);
  assert.equal(await x.startoweCzeka(), false); assert.ok((await zal("192.168.1.20")).access_token);
  assert.match((await c.functions.invoke("serwer-lokalny", { body: { action: "kod-odzyskiwania" } })).data.kod, /^([A-Z0-9]{4}-){4}/);
  await x.stop(); x = nowyS(); await x.start(); assert.equal(await x.kontoStartowe(), false); assert.equal((await x.baza.q("select count(*)::int n from public.sk_profiles where role='super_admin'"))[0].n, 1); await x.stop(); fs.rmSync(d, { recursive: true, force: true });
});
