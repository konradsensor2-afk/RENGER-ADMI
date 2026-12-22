// SK NEXILIS · RENGER RC 1.5 · Supabase CCTVG: konta (e-mail, hasło, rola, przydział programów).
//  { action: "add", email, password?, role, full_name, apps[] }  { action: "password", user_id, password }  { action: "code", user_id }
// Uprawnienia (Super Admin + 2FA) sprawdza baza z tokenem wywołującego. Klucz serwisowy nie opuszcza serwera.
import { createClient } from "npm:@supabase/supabase-js@2";
import { checkPassword, createAccount, setPassword } from "./konta.ts";
const cors = { "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { ...cors, "Content-Type": "application/json", "Cache-Control": "no-store" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Dozwolona tylko metoda POST" }, 405);
  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return json({ error: "Brak zalogowania" }, 401);
  let p: Record<string, unknown>;
  try { p = await req.json(); } catch { return json({ error: "Nieprawidłowe dane" }, 400); }
  const url = Deno.env.get("SUPABASE_URL")!, opt = { auth: { persistSession: false, autoRefreshToken: false } };
  const caller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, { ...opt, global: { headers: { Authorization: auth } } });
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, opt);
  const id = String(p.user_id ?? ""), pass = typeof p.password === "string" ? p.password : "";
  try {
    if (p.action === "add") {
      const email = String(p.email ?? "").trim().toLowerCase(), role = String(p.role ?? "");
      const bad = checkPassword(pass, email, role); if (bad) return json({ error: bad }, 400);
      const { data, error } = await caller.rpc("sk_admin_add_email", { p_email: email, p_role: role, p_full_name: p.full_name ? String(p.full_name) : null, p_apps: Array.isArray(p.apps) ? p.apps.map(String) : [] });
      if (error) return json({ error: error.message }, 403);
      return json({ ok: true, email, ...(await createAccount(admin, data, pass)) });
    }
    if (p.action === "password") {
      const { data: t } = await caller.from("sk_profiles").select("email,role").eq("id", id).maybeSingle();
      const bad = !pass ? "Podaj hasło" : checkPassword(pass, t?.email ?? "", t?.role ?? ""); if (bad) return json({ error: bad }, 400);
      const { data: email, error } = await caller.rpc("sk_admin_password_allowed", { p_user: id });
      if (error) return json({ error: error.message }, 403);
      await setPassword(admin, id, pass);
      return json({ ok: true, email });
    }
    if (p.action === "code") {
      const { data: email, error } = await caller.rpc("sk_admin_login_code_allowed", { p_user: id });
      if (error) return json({ error: error.message }, 403);
      const { data, error: e2 } = await admin.auth.admin.generateLink({ type: "magiclink", email });
      if (e2 || !data?.properties?.email_otp) return json({ error: "Nie utworzono kodu: " + (e2?.message ?? "brak kodu") }, 502);
      return json({ ok: true, email, code: data.properties.email_otp });
    }
    return json({ error: "Nieznana operacja" }, 400);
  } catch (e) { return json({ error: (e as Error).message }, 502); }
});
