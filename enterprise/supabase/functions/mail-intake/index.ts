// SK NEXILIS · RENGER · Funkcja Edge: odbiór awizacji ze służbowej skrzynki (IMAP).
// Wywołania:
//  * harmonogram (pg_cron + pg_net co minutę): nagłówek x-renger-cron = sekret RENGER_CRON_SECRET, action "run";
//  * Super Admin z 2FA w Administrator Studio: action "test" (test połączenia) lub "run" (odbierz teraz).
// Sekrety (tylko w Supabase → Edge Functions → Secrets): RENGER_IMAP_PASSWORD, RENGER_CRON_SECRET.
// Konfiguracja bez sekretów: sk_settings "mail.imap" {host, port, tls, mailbox, user, authserv_id}.
// Wdrożenie: supabase functions deploy mail-intake --no-verify-jwt (JWT sprawdzany w kodzie dla użytkowników).
import { createClient } from "npm:@supabase/supabase-js@2";
import { imapClient, loadConfig, runIntake } from "./intake.ts";

const cors = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

function safeEqual(a: string, b: string) {
  if (!a || !b || a.length !== b.length) return false;
  let r = 0; for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Dozwolona tylko metoda POST" }, 405);
  const url = Deno.env.get("SUPABASE_URL")!;
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const body = await req.json().catch(() => ({})) as { action?: string };

  // 1) Harmonogram
  const cronHeader = req.headers.get("x-renger-cron") ?? "";
  if (cronHeader) {
    if (!safeEqual(cronHeader, Deno.env.get("RENGER_CRON_SECRET") ?? "")) return json({ error: "Brak uprawnień" }, 401);
    try { return json({ ok: true, ...(await runIntake(admin, await loadConfig(admin))) }); }
    catch (e) { return json({ error: (e as Error).message }, 500); }
  }

  // 2) Super Admin z 2FA (uprawnienie sprawdza baza)
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return json({ error: "Brak zalogowania" }, 401);
  const asCaller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: authHeader } }, auth: { persistSession: false } });
  const { error: authErr } = await asCaller.rpc("sk_admin_diagnostics");
  if (authErr) return json({ error: authErr.message }, 403);
  try {
    const cfg = await loadConfig(admin);
    if (body.action === "run") return json({ ok: true, ...(await runIntake(admin, cfg)) });
    const client = imapClient(cfg);
    await client.connect();
    const status = await client.status(cfg.mailbox, { messages: true, unseen: true });
    await client.logout().catch(() => {});
    return json({ ok: true, mailbox: cfg.mailbox, messages: status.messages, unseen: status.unseen,
      authserv_id: cfg.authserv_id || null, warning: cfg.authserv_id ? null : "Ustaw authserv_id (nazwa serwera w nagłówku Authentication-Results)" });
  } catch (e) {
    return json({ error: "Poczta: " + (e as Error).message }, 502);
  }
});
