// SK NEXILIS · RENGER RC 1.4 · Supabase CCTVG: konta po e-mailu.
//  { action: "add", email, role, full_name } – dopisuje e-mail i zakłada konto bez hasła
//  { action: "code", user_id }               – jednorazowy kod logowania do przekazania pracownikowi
// Uprawnienia (Super Admin + 2FA) sprawdza baza z tokenem wywołującego. Klucz serwisowy nie opuszcza serwera.
import { createClient } from "npm:@supabase/supabase-js@2";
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

  if (p.action === "add") {
    const { data, error } = await caller.rpc("sk_admin_add_email", { p_email: String(p.email ?? ""), p_role: String(p.role ?? ""), p_full_name: p.full_name ? String(p.full_name) : null });
    if (error) return json({ error: error.message }, 403);
    if (data.user_id) return json({ ok: true, email: data.email, user_id: data.user_id });
    const { data: c, error: e2 } = await admin.auth.admin.createUser({ email: data.email, email_confirm: true });
    if (e2) {
      await caller.rpc("sk_admin_revoke_invitation", { p_id: data.invitation_id });
      return json({ error: "Nie założono konta: " + e2.message }, 502);
    }
    return json({ ok: true, email: data.email, user_id: c.user.id });
  }
  if (p.action === "code") {
    const { data: email, error } = await caller.rpc("sk_admin_login_code_allowed", { p_user: String(p.user_id ?? "") });
    if (error) return json({ error: error.message }, 403);
    const { data, error: e2 } = await admin.auth.admin.generateLink({ type: "magiclink", email });
    if (e2 || !data?.properties?.email_otp) return json({ error: "Nie utworzono kodu: " + (e2?.message ?? "brak kodu") }, 502);
    return json({ ok: true, email, code: data.properties.email_otp });
  }
  return json({ error: "Nieznana operacja" }, 400);
});
