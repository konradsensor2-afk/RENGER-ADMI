// SK NEXILIS · RENGER · Administrator Studio
// Funkcja Edge: odzyskiwanie dostępu – reset 2FA użytkownika, który zgubił telefon z kodami.
// Autoryzację (drugi Super Admin, świeże 2FA, przepisany e-mail, nie własne konto)
// wykonuje baza w sk_admin_authorize_mfa_reset() z tokenem wywołującego.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Dozwolona tylko metoda POST" }, 405);
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return json({ error: "Brak zalogowania" }, 401);

  let body: { user_id?: string; confirm?: string; reason?: string };
  try { body = await req.json(); } catch { return json({ error: "Nieprawidłowe dane" }, 400); }
  if (!body.user_id || !body.confirm || !body.reason) return json({ error: "Podaj użytkownika, potwierdzenie i powód" }, 400);

  const url = Deno.env.get("SUPABASE_URL")!;
  const asCaller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: authHeader } }, auth: { persistSession: false },
  });
  const { data: requestId, error } = await asCaller.rpc("sk_admin_authorize_mfa_reset", {
    p_user: body.user_id, p_confirm: body.confirm, p_reason: body.reason,
  });
  if (error) return json({ error: error.message }, 403);

  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const { data: factors, error: listError } = await admin.auth.admin.mfa.listFactors({ userId: body.user_id });
  if (listError) return json({ error: "Nie odczytano czynników 2FA: " + listError.message }, 502);
  let removed = 0;
  for (const f of factors?.factors ?? []) {
    const { error: delError } = await admin.auth.admin.mfa.deleteFactor({ userId: body.user_id, id: f.id });
    if (!delError) removed++;
  }
  await admin.from("sk_recovery_requests").update({ completed_at: new Date().toISOString() }).eq("id", requestId);
  return json({ ok: true, removed_factors: removed, request_id: requestId });
});
