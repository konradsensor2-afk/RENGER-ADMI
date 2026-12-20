// SK NEXILIS · RENGER · Administrator Studio
// Funkcja Edge: zaproszenie użytkownika na zweryfikowany adres służbowy.
// Wszystkie sprawdzenia uprawnień (Super Admin, 2FA aal2, świeże 2FA dla roli
// super_admin, zweryfikowana domena) wykonuje baza w sk_admin_create_invitation()
// z tokenem WYWOŁUJĄCEGO. Klucz serwisowy służy wyłącznie do wysłania e-maila
// zaproszenia i nigdy nie opuszcza serwera.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const ROLES = new Set(["super_admin", "komendant", "ochrona", "patrol"]);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Dozwolona tylko metoda POST" }, 405);

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return json({ error: "Brak zalogowania" }, 401);

  let payload: { email?: string; role?: string; full_name?: string };
  try { payload = await req.json(); } catch { return json({ error: "Nieprawidłowe dane" }, 400); }
  const email = String(payload.email ?? "").trim().toLowerCase();
  const role = String(payload.role ?? "");
  const fullName = payload.full_name ? String(payload.full_name).slice(0, 120) : null;
  if (!/^[^@\s]+@[a-z0-9.-]+\.[a-z]{2,}$/.test(email)) return json({ error: "Nieprawidłowy adres e-mail" }, 400);
  if (!ROLES.has(role)) return json({ error: "Nieprawidłowa rola" }, 400);

  const url = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const redirectTo = Deno.env.get("RENGER_APP_URL") ?? undefined;

  // 1) Decyzja w bazie, z tokenem osoby zapraszającej (RLS + 2FA)
  const asCaller = createClient(url, anonKey, { global: { headers: { Authorization: authHeader } }, auth: { persistSession: false } });
  const { data: invitationId, error: rpcError } = await asCaller.rpc("sk_admin_create_invitation", {
    p_email: email, p_role: role, p_full_name: fullName,
  });
  if (rpcError) return json({ error: rpcError.message }, 403);

  // 2) Wysłanie e-maila zaproszenia przez Supabase Auth
  const admin = createClient(url, serviceKey, { auth: { persistSession: false } });
  const { error: inviteError } = await admin.auth.admin.inviteUserByEmail(email, {
    redirectTo, data: { full_name: fullName },
  });
  if (inviteError) {
    await asCaller.rpc("sk_admin_revoke_invitation", { p_id: invitationId });
    return json({ error: "Nie wysłano zaproszenia: " + inviteError.message }, 502);
  }
  return json({ ok: true, invitation_id: invitationId });
});
