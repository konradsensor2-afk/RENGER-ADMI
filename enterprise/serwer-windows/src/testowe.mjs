// WERSJA TESTOWA: zmyślone konta i dane do sprawdzenia Managera i Ochrony. Używane tylko w programie zbudowanym jako testowy.
import { createClient } from "@supabase/supabase-js";
export const HASLO = "Proba-2026-ok", KONTA = [["komendant", "komendant", "Kamil Komendant"], ["ochrona", "ochrona", "Olga Ochrona"], ["patrol", "patrol", "Piotr Patrol"]];
export async function daneTestowe(s) {
  if (s.ust.testowe || !s.klucz) return false;
  const kl = () => createClient(s.baza_url, s.sek.publiczny, { auth: { persistSession: false, autoRefreshToken: false } }), ok = (o, r) => { if (r.error) throw new Error("Dane testowe – " + o + ": " + r.error.message); return r.data; };
  const mam = new Set((await s.baza.q("select email from public.sk_profiles")).map(x => x.email)), a = kl();
  for (const [l, role, full_name] of KONTA) { const email = l + "@renger.local"; if (mam.has(email)) continue; ok("konto " + l, await a.functions.invoke("start-konfiguracji", { body: { key: s.klucz, action: "add", email, role, full_name, password: HASLO, apps: [] } })); }
  const zal = async l => { const c = kl(); ok("logowanie " + l, await c.auth.signInWithPassword({ email: l + "@renger.local", password: HASLO })); return c; }, k = await zal("komendant"), o = await zal("ochrona");
  const id = async l => (await s.baza.q("select id from public.sk_profiles where email=$1", [l + "@renger.local"]))[0].id, t = h => new Date(Date.now() + h * 36e5).toISOString();
  if (!(await s.baza.q("select 1 from public.sk_sites limit 1")).length) {
    const ob = ok("obiekt", await k.rpc("sk_site_save", { p_id: null, p_name: "Zakład testowy", p_address: "ul. Próbna 1", p_note: null }));
    for (const n of ["Brama główna", "Magazyn"]) { const p = ok("posterunek", await k.rpc("sk_post_save", { p_id: null, p_site: ob, p_name: n })); for (const l of ["ochrona", "patrol"]) ok("załoga", await k.rpc("sk_post_member", { p_post: p, p_user: await id(l), p_on: true })); }
  }
  if (!(await s.baza.q("select 1 from public.sk_awizacje limit 1")).length) ok("awizacje", await o.from("sk_awizacje").insert([
    { kind: "dostawa", company: "Firma Próbna A (test)", plates: ["TEST123"], persons: [{ name: "Jan Testowy" }], valid_from: t(-1), valid_to: t(10) },
    { kind: "osoba", company: "Firma Próbna B (test)", plates: ["TEST456"], persons: [{ name: "Anna Testowa" }, { name: "Marek Testowy" }], valid_from: t(-1), valid_to: t(30) },
    { kind: "dostawa", company: "Firma Próbna C (test)", plates: ["TEST789"], persons: [{ name: "Ewa Testowa" }], valid_from: t(20), valid_to: t(32) }].map(x => ({ ...x, client_uuid: crypto.randomUUID() }))));
  s.ust.testowe = new Date().toISOString(); s.zapiszUst(); s.log("Dodano dane testowe"); return true;
}
