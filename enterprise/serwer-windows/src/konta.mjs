// Logowanie: login (lub e-mail) i hasło, 2FA (TOTP), kody jednorazowe. Punkty końcowe zgodne z Supabase Auth.
import { createHash, createHmac, randomBytes, randomInt, scrypt as scryptCb, timingSafeEqual } from "node:crypto";
import { promisify } from "node:util";
import qrcode from "qrcode-generator";
const scrypt = promisify(scryptCb), b64 = x => Buffer.from(x).toString("base64url"), sha = t => createHash("sha256").update(t).digest("hex");
// Konto startowe w każdej instalacji (decyzja właściciela 2026-12-26). Z innego komputera nie zadziała, dopóki nie ma ustawionego 2FA.
export const START_LOGIN = "superadmin", START_HASLO = "superadmin123";
export const DOMENA = "@renger.local", WAZNOSC = 3600, SESJA_DNI = 30;
/** Login bez e-maila zapisujemy jako login@renger.local (tylko wewnętrznie). Adres e-mail zostaje adresem. */
export function pelny(login) {
  const s = String(login || "").trim().toLowerCase(); if (s.includes("@")) return s;
  return s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/ł/g, "l").replace(/\s+/g, ".") + DOMENA;
}
export const krotki = e => String(e || "").endsWith(DOMENA) ? e.slice(0, -DOMENA.length) : e;
export const loginOk = e => e.endsWith(DOMENA) ? /^[a-z0-9][a-z0-9._-]{2,39}$/.test(e.slice(0, -DOMENA.length)) : /^[^@\s]+@[a-z0-9.-]+\.[a-z]{2,}$/.test(e);

export async function hasloSkrot(h) { const s = randomBytes(16), k = await scrypt(h.normalize("NFC"), s, 32, { N: 16384, r: 8, p: 1 }); return `scrypt$16384$8$1$${s.toString("base64")}$${k.toString("base64")}`; }
async function hasloPasuje(h, zapis) {
  const [, N, r, p, s, k] = String(zapis || "scrypt$16384$8$1$AAAAAAAAAAAAAAAAAAAAAA==$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=").split("$"), cel = Buffer.from(k, "base64");
  const x = await scrypt(String(h).normalize("NFC"), Buffer.from(s, "base64"), cel.length, { N: +N, r: +r, p: +p }); return timingSafeEqual(x, cel) && !!zapis;
}
const A32 = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
export function base32(buf) { let b = 0, n = 0, o = ""; for (const x of buf) { b = (b << 8) | x; n += 8; while (n >= 5) { o += A32[(b >>> (n - 5)) & 31]; n -= 5; } b &= (1 << n) - 1; } if (n) o += A32[(b << (5 - n)) & 31]; return o; }
function odBase32(s) { let b = 0, n = 0; const o = []; for (const c of s) { b = (b << 5) | A32.indexOf(c); n += 5; if (n >= 8) { o.push((b >>> (n - 8)) & 255); n -= 8; } b &= (1 << n) - 1; } return Buffer.from(o); }
export function totp(sekret, licznik) { const m = Buffer.alloc(8); m.writeBigUInt64BE(BigInt(licznik)); const h = createHmac("sha1", odBase32(sekret)).update(m).digest(), o = h[19] & 15; return String((h.readUInt32BE(o) & 0x7fffffff) % 1e6).padStart(6, "0"); }

const E = (status, error_code, msg) => { throw Object.assign(new Error(msg), { auth: true, status, error_code }); };
export class Konta {
  constructor(baza, sekret) { this.b = baza; this.s = sekret; this.proby = new Map(); }
  // ---------- tokeny ----------
  podpisz(p) { const t = b64(JSON.stringify({ alg: "HS256", typ: "JWT" })) + "." + b64(JSON.stringify(p)); return t + "." + createHmac("sha256", this.s).update(t).digest("base64url"); }
  odczytaj(tok) {
    const c = String(tok || "").split("."); if (c.length !== 3 || tok.length > 8000) return null;
    const a = createHmac("sha256", this.s).update(c[0] + "." + c[1]).digest(), b = Buffer.from(c[2], "base64url"); if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
    try { const p = JSON.parse(Buffer.from(c[1], "base64url")); return p.exp > Date.now() / 1000 ? p : null; } catch { return null; }
  }
  /** Token osoby działa tylko, gdy jej sesja nadal istnieje (blokada i wylogowanie działają od razu). */
  async kto(tok) { const p = this.odczytaj(tok); if (!p?.session_id || !p.sub) return null; return (await this.b.q("select 1 from auth.sessions where id=$1 and user_id=$2", [p.session_id, p.sub])).length ? p : null; }
  // ---------- blokada zgadywania ----------
  hamulec(klucz, max = 6, min = 5) { const t = Date.now(), x = this.proby.get(klucz); if (x && x.do > t && x.n >= max) E(429, "over_request_rate_limit", `Za dużo prób. Spróbuj ponownie za ${Math.ceil((x.do - t) / 6e4)} min.`);
    return { zle: () => { const y = this.proby.get(klucz); this.proby.set(klucz, { n: (y && y.do > t ? y.n : 0) + 1, do: t + min * 6e4 }); if (this.proby.size > 5000) this.proby.delete(this.proby.keys().next().value); }, dobrze: () => this.proby.delete(klucz) }; }
  // ---------- osoba i sesja ----------
  async osoba(id) {
    const u = (await this.b.q("select id,email,email_confirmed_at,last_sign_in_at,created_at,updated_at from auth.users where id=$1", [id]))[0]; if (!u) return null;
    const f = await this.b.q("select id,friendly_name,factor_type,status,created_at,updated_at from auth.mfa_factors where user_id=$1 order by created_at", [id]);
    return { ...u, aud: "authenticated", role: "authenticated", phone: "", confirmed_at: u.email_confirmed_at, app_metadata: { provider: "email", providers: ["email"] }, user_metadata: {}, identities: [], factors: f, is_anonymous: false };
  }
  async sesja(uid, metoda, sid = null, tx = null) {
    const wyk = async t => {
      let s;
      if (!sid) s = (await t.query("insert into auth.sessions(user_id, amr) values ($1,$2) returning *", [uid, JSON.stringify([{ method: metoda, timestamp: Math.floor(Date.now() / 1000) }])])).rows[0];
      else if (metoda === "totp") s = (await t.query("update auth.sessions set aal='aal2', updated_at=now(), amr = $2::jsonb || (select coalesce(jsonb_agg(x),'[]') from jsonb_array_elements(amr) x where x->>'method' <> 'totp') where id=$1 returning *", [sid, JSON.stringify([{ method: "totp", timestamp: Math.floor(Date.now() / 1000) }])])).rows[0];
      else s = (await t.query("update auth.sessions set updated_at=now() where id=$1 returning *", [sid])).rows[0];
      if (!s) E(403, "session_not_found", "Sesja wygasła – zaloguj się ponownie");
      const r = randomBytes(24).toString("base64url"); await t.query("insert into auth.refresh_tokens(hash, session_id) values ($1,$2)", [sha(r), s.id]); return { s, r };
    };
    const { s, r } = tx ? await wyk(tx) : await this.b.tx(wyk), u = await (tx ? null : this.osoba(uid));
    return { s, r, u };
  }
  odpowiedz({ s, r }, u) {
    const iat = Math.floor(Date.now() / 1000), exp = iat + WAZNOSC;
    const access_token = this.podpisz({ aud: "authenticated", role: "authenticated", iss: "renger", sub: u.id, email: u.email, phone: "", iat, exp, session_id: s.id, aal: s.aal, amr: s.amr, app_metadata: {}, user_metadata: {}, is_anonymous: false });
    return { access_token, token_type: "bearer", expires_in: WAZNOSC, expires_at: exp, refresh_token: r, user: u };
  }
  async zaloguj(b, ip) {
    const email = pelny(b.email), h1 = this.hamulec("l:" + email), h2 = this.hamulec("i:" + ip, 40);
    const u = (await this.b.q("select u.id, u.encrypted_password h, p.is_active a from auth.users u left join public.sk_profiles p on p.id=u.id where u.email=$1", [email]))[0];
    if (!await hasloPasuje(b.password || "", u?.h)) { h1.zle(); h2.zle(); E(400, "invalid_credentials", "Invalid login credentials"); }
    if (!u.a) E(400, "user_banned", "To konto jest zablokowane. Skontaktuj się z administratorem.");
    if (b.password === START_HASLO && !/^(::ffff:)?127\.0\.0\.1$|^::1$/.test(ip) && !(await this.b.q("select 1 from auth.mfa_factors where user_id=$1 and status='verified'", [u.id])).length) E(403, "first_login_local", "Pierwsze logowanie tym hasłem zrób na komputerze, na którym jest serwer.");
    h1.dobrze();
    await this.b.q("update auth.users set last_sign_in_at=now() where id=$1", [u.id]);
    const x = await this.sesja(u.id, "password"); return this.odpowiedz(x, x.u);
  }
  async odswiez(b) {
    const h = sha(String(b.refresh_token || ""));
    const w = await this.b.tx(async t => {
      const r = (await t.query("select r.*, s.user_id, s.created_at sc from auth.refresh_tokens r join auth.sessions s on s.id=r.session_id where r.hash=$1", [h])).rows[0];
      if (!r) return { e: 1 };
      if (Date.now() - new Date(r.sc) > SESJA_DNI * 864e5) { await t.query("delete from auth.sessions where id=$1", [r.session_id]); return { e: 1 }; }
      // Ponowne użycie starego tokenu (poza krótkim oknem na zerwane połączenie) = możliwa kradzież → koniec sesji
      if (r.used_at && Date.now() - new Date(r.used_at) > 60000) { await t.query("delete from auth.sessions where id=$1", [r.session_id]); return { e: 1 }; }
      await t.query("update auth.refresh_tokens set used_at=coalesce(used_at,now()) where hash=$1", [h]);
      await t.query("delete from auth.refresh_tokens where session_id=$1 and used_at < now() - interval '1 day'", [r.session_id]);
      return { ...(await this.sesja(r.user_id, "refresh", r.session_id, t)), uid: r.user_id };
    });
    if (w.e) E(400, "refresh_token_not_found", "Invalid Refresh Token: Refresh Token Not Found"); return this.odpowiedz(w, await this.osoba(w.uid));
  }
  async kod(b, ip) {
    const email = pelny(b.email), h = this.hamulec("k:" + email), h2 = this.hamulec("i:" + ip, 40);
    const u = (await this.b.q("select u.id, o.hash, o.expires_at, o.tries from auth.users u join auth.one_time_tokens o on o.user_id=u.id join public.sk_profiles p on p.id=u.id and p.is_active where u.email=$1", [email]))[0];
    const ok = u && u.tries < 6 && new Date(u.expires_at) > new Date() && u.hash === sha(u.id + ":" + String(b.token || ""));
    if (!ok) { h.zle(); h2.zle(); if (u) await this.b.q("update auth.one_time_tokens set tries=tries+1 where user_id=$1", [u.id]); E(403, "otp_expired", "Token has expired or is invalid"); }
    h.dobrze(); await this.b.q("delete from auth.one_time_tokens where user_id=$1", [u.id]); const x = await this.sesja(u.id, "otp"); return this.odpowiedz(x, x.u);
  }
  async nowyKod(email) { const u = (await this.b.q("select id from auth.users where email=$1", [email]))[0]; if (!u) E(404, "user_not_found", "Nie ma takiego konta");
    const k = String(randomInt(0, 1e8)).padStart(8, "0"); await this.b.q("insert into auth.one_time_tokens(user_id,hash,expires_at) values ($1,$2,now()+interval '1 hour') on conflict (user_id) do update set hash=excluded.hash, expires_at=excluded.expires_at, tries=0", [u.id, sha(u.id + ":" + k)]); return { k, u }; }
  async utworz({ email, password }) { const e = pelny(email); if (!loginOk(e)) E(400, "validation_failed", "Nieprawidłowy login");
    try { return (await this.b.q("insert into auth.users(email, encrypted_password) values ($1,$2) returning id", [e, password ? await hasloSkrot(password) : null]))[0].id; } catch (x) { if (x.code === "23505") E(422, "email_exists", "Ten login już istnieje"); throw x; } }
  async haslo(id, h) { await this.b.q("update auth.users set encrypted_password=$2, updated_at=now() where id=$1", [id, await hasloSkrot(h)]); }

  // ---------- punkty końcowe /auth/v1 ----------
  async obsluz(sciezka, metoda, b, kto, serwis, ip, url) {
    const p = sciezka.split("/").filter(Boolean);
    if (p[0] === "token" && metoda === "POST") return url.searchParams.get("grant_type") === "password" ? this.zaloguj(b, ip) : this.odswiez(b);
    if (p[0] === "verify" && metoda === "POST") return this.kod(b, ip);
    if ((p[0] === "otp" || p[0] === "recover") && metoda === "POST") E(400, "email_provider_disabled", "Ten serwer nie wysyła kodów e-mailem. Nowe hasło albo kod nadaje administrator w Konfiguracji serwera.");
    if (p[0] === "health" || p[0] === "settings") return { name: "RENGER", external: { email: true }, disable_signup: true };
    if (p[0] === "admin") {
      if (!serwis) E(403, "not_admin", "Brak uprawnień");
      if (p[1] === "users" && !p[2] && metoda === "POST") return this.osoba(await this.utworz(b));
      if (p[1] === "users" && p[2] && !p[3] && metoda === "PUT") { if (b.password) await this.haslo(p[2], b.password); return this.osoba(p[2]); }
      if (p[1] === "users" && p[3] === "factors") { if (metoda === "GET") return (await this.osoba(p[2]))?.factors || []; if (metoda === "DELETE") { await this.b.q("delete from auth.mfa_factors where id=$1 and user_id=$2", [p[4], p[2]]); return { id: p[4] }; } }
      if (p[1] === "generate_link" && metoda === "POST") { const { k, u } = await this.nowyKod(pelny(b.email)); return { ...(await this.osoba(u.id)), action_link: "", email_otp: k, hashed_token: "", redirect_to: "", verification_type: b.type }; }
      E(404, "not_found", "Nieobsługiwane");
    }
    if (!kto) E(401, "no_authorization", "Zaloguj się ponownie");
    if (p[0] === "user" && metoda === "GET") return this.osoba(kto.sub);
    if (p[0] === "user" && metoda === "PUT") { const f = (await this.b.q("select 1 from auth.mfa_factors where user_id=$1 and status='verified'", [kto.sub])).length;
      if (!b.password) E(400, "validation_failed", "Można zmienić tylko hasło"); if (f && kto.aal !== "aal2") E(401, "insufficient_aal", "Najpierw potwierdź kod 2FA");
      if (b.password.length < 10 || b.password.length > 72 || !/\d/.test(b.password) || !/\p{L}/u.test(b.password)) E(422, "weak_password", "Hasło: co najmniej 10 znaków, litery i cyfry");
      await this.haslo(kto.sub, b.password); await this.b.q("delete from auth.sessions where user_id=$1 and id<>$2", [kto.sub, kto.session_id]); return this.osoba(kto.sub); }
    if (p[0] === "logout") { const s = url.searchParams.get("scope"); await this.b.q(s === "local" ? "delete from auth.sessions where id=$2 and user_id=$1" : s === "others" ? "delete from auth.sessions where user_id=$1 and id<>$2" : "delete from auth.sessions where user_id=$1 and $2::uuid is not null", [kto.sub, kto.session_id]); return null; }
    if (p[0] === "factors") return this.czynniki(p, metoda, b, kto);
    E(404, "not_found", "Nieobsługiwane");
  }
  async czynniki(p, metoda, b, kto) {
    const mam = await this.b.q("select * from auth.mfa_factors where user_id=$1", [kto.sub]), zweryf = mam.filter(f => f.status === "verified");
    if (!p[1] && metoda === "POST") {
      if (b.factor_type !== "totp") E(400, "validation_failed", "Obsługiwany jest tylko kod z aplikacji (TOTP)"); if (zweryf.length && kto.aal !== "aal2") E(403, "insufficient_aal", "Najpierw potwierdź kod 2FA"); if (mam.length >= 10) E(422, "too_many_enrolled_mfa_factors", "Za dużo urządzeń 2FA");
      const secret = base32(randomBytes(20)), f = (await this.b.q("insert into auth.mfa_factors(user_id,friendly_name,secret) values ($1,$2,$3) returning id", [kto.sub, String(b.friendly_name || "RENGER").slice(0, 80), secret]))[0];
      const uri = `otpauth://totp/RENGER:${encodeURIComponent(krotki(kto.email))}?secret=${secret}&issuer=RENGER&algorithm=SHA1&digits=6&period=30`, q = qrcode(0, "M"); q.addData(uri); q.make();
      return { id: f.id, type: "totp", friendly_name: b.friendly_name, totp: { qr_code: q.createSvgTag({ cellSize: 4, margin: 8 }).replace(/#/g, "%23"), secret, uri } };
    }
    const f = mam.find(x => x.id === p[1]); if (!f) E(404, "mfa_factor_not_found", "Nie ma takiego urządzenia 2FA");
    if (!p[2] && metoda === "DELETE") { if (f.status === "verified" && kto.aal !== "aal2") E(403, "insufficient_aal", "Najpierw potwierdź kod 2FA"); await this.b.q("delete from auth.mfa_factors where id=$1", [f.id]); if (f.status === "verified") await this.b.q("update auth.sessions set aal='aal1' where user_id=$1 and not exists (select 1 from auth.mfa_factors where user_id=$1 and status='verified')", [kto.sub]); return { id: f.id }; }
    if (p[2] === "challenge" && metoda === "POST") { await this.b.q("delete from auth.mfa_challenges where created_at < now() - interval '10 minutes'"); const c = (await this.b.q("insert into auth.mfa_challenges(factor_id) values ($1) returning id, created_at", [f.id]))[0]; return { id: c.id, type: "totp", expires_at: Math.floor(new Date(c.created_at) / 1000) + 300 }; }
    if (p[2] === "verify" && metoda === "POST") {
      const h = this.hamulec("m:" + kto.sub, 8), c = (await this.b.q("select * from auth.mfa_challenges where id=$1 and factor_id=$2 and created_at > now() - interval '5 minutes'", [b.challenge_id, f.id]))[0]; if (!c) E(422, "mfa_challenge_expired", "Kod wygasł – spróbuj ponownie");
      const t = Math.floor(Date.now() / 30000), kod = String(b.code || ""), traf = [t, t - 1, t + 1].find(x => totp(f.secret, x) === kod);
      if (traf === undefined) { h.zle(); E(422, "mfa_verification_failed", "Kod 2FA jest nieprawidłowy"); }
      if (traf <= Number(f.last_counter)) E(422, "mfa_verification_failed", "Ten kod był już użyty. Poczekaj na następny.");
      h.dobrze(); await this.b.q("update auth.mfa_factors set status='verified', last_counter=$2, updated_at=now() where id=$1", [f.id, traf]); await this.b.q("delete from auth.mfa_challenges where id=$1", [c.id]);
      const x = await this.sesja(kto.sub, "totp", kto.session_id); return this.odpowiedz(x, x.u);
    }
    E(404, "not_found", "Nieobsługiwane");
  }
}
