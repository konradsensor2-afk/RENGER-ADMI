// WERSJA TESTOWA: zmyślone konta i dane do sprawdzenia Managera i Ochrony. Używane tylko w programie zbudowanym jako testowy.
// Role Super Administratora, Komendanta i Ochrony są nadane od razu. Patrol NFC nadaje osoba testująca (Konfiguracja serwera → Ludzie).
// Wszystko zapisujemy wprost w bazie, z uprawnieniami danej osoby – bez połączeń sieciowych.
import { createHash, randomBytes, randomUUID } from "node:crypto";
import { base32, DOMENA, START_HASLO, START_LOGIN } from "./konta.mjs";
export const HASLO = "Proba-2026-ok", KONTA = [[START_LOGIN, "super_admin", "Super Admin"], ["komendant", "komendant", "Kamil Komendant"], ["ochrona", "ochrona", "Olga Ochrona"]];
export async function daneTestowe(s) {
  if (s.ust.testoweKonta || !s.klucz) return false;   // testoweKonta: także starsza wersja testowa dostaje brakujące konto superadmin
  const h = createHash("sha256").update(s.klucz).digest("hex"), id = {};
  for (const [l, rola, imie] of KONTA) {
    const email = l + DOMENA, mam = (await s.baza.q("select id from public.sk_profiles where email=$1", [email]))[0]; if (mam) { id[l] = mam.id; continue; }
    await s.baza.q("select public.sk_setup_add($1,$2,$3,$4,'{}')", [h, email, rola, imie]); id[l] = await s.konta.utworz({ email, password: l === START_LOGIN ? START_HASLO : HASLO });
    await s.baza.q("select public.sk_account_mark_managed($1)", [id[l]]); await s.baza.q("update public.sk_profiles set is_active=true where id=$1 and not is_active", [id[l]]);
  }
  // 2FA Super Administratora zostaje obowiązkowe: sekret jest losowy dla każdej instalacji, a program testowy sam pokazuje aktualny kod
  if (!s.sek.test2fa) { s.sek.test2fa = base32(randomBytes(20)); await s.baza.q("insert into auth.mfa_factors(user_id,friendly_name,secret,status) values ($1,'Wersja testowa',$2,'verified')", [id[START_LOGIN], s.sek.test2fa]); s.zapiszSek(); }
  const jako = (l, sql, p) => s.baza.jako({ sub: id[l], email: l + DOMENA, role: "authenticated", aal: "aal1", iat: Math.floor(Date.now() / 1000) }, t => t.query(sql, p)), t = g => new Date(Date.now() + g * 36e5).toISOString();
  if (!(await s.baza.q("select 1 from public.sk_sites limit 1")).length) {
    const ob = (await jako("komendant", "select public.sk_site_save(null,'Zakład testowy','ul. Próbna 1',null) id")).rows[0].id;
    for (const n of ["Brama główna", "Magazyn"]) { const p = (await jako("komendant", "select public.sk_post_save(null,$1,$2) id", [ob, n])).rows[0].id; await jako("komendant", "select public.sk_post_member($1,$2,true)", [p, id.ochrona]); }
  }
  if (!(await s.baza.q("select 1 from public.sk_awizacje limit 1")).length) for (const [kind, company, plate, osoby, od, do_] of [
    ["dostawa", "Firma Próbna A (test)", "TEST123", ["Jan Testowy"], -1, 10], ["osoba", "Firma Próbna B (test)", "TEST456", ["Anna Testowa", "Marek Testowy"], -1, 30], ["dostawa", "Firma Próbna C (test)", "TEST789", ["Ewa Testowa"], 20, 32]])
    await jako("ochrona", "insert into public.sk_awizacje(kind,company,plates,persons,valid_from,valid_to,client_uuid) values ($1,$2,array[$3::text],$4,$5,$6,$7)", [kind, company, plate, JSON.stringify(osoby.map(name => ({ name }))), t(od), t(do_), randomUUID()]);
  if (!(await s.baza.q("select 1 from public.sk_checkpoints limit 1")).length) {   // trasa dla Patrolu NFC
    const tr = (await s.baza.q("insert into public.sk_routes(name,max_duration_min) values ('Obchód testowy',30) on conflict (name) do update set is_active=true returning id"))[0].id;
    for (const [i, [tag, n]] of [["04A1B2C301", "Brama główna"], ["04A1B2C302", "Magazyn – wejście"], ["04A1B2C303", "Parking"], ["04A1B2C304", "Rozdzielnia"]].entries()) await s.baza.q("with p as (insert into public.sk_checkpoints(tag_uid,name) values ($1,$2) returning id) insert into public.sk_route_points(route_id,checkpoint_id,seq) select $3::uuid, id, $4::int from p", [tag, n, tr, i + 1]);
  }
  s.ust.testowe ||= new Date().toISOString(); s.ust.testoweKonta = 2; s.zapiszUst(); s.log("Dodano dane testowe"); return true;
}
