// SK NEXILIS · RENGER · Administrator Studio
// Funkcja Edge: kopia zapasowa danych do prywatnego kosza "sk-backups" (JSON.gz + SHA-256).
// Uprawnienie (Super Admin z 2FA) sprawdza baza: sk_admin_diagnostics() z tokenem wywołującego.
// action: "ping" (diagnostyka) | "backup" (wykonaj kopię)
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

// Tabele objęte kopią (dziennik audytu też – tylko do odczytu, ale musi przetrwać awarię)
const TABLES = [
  "sk_profiles", "sk_invitations", "sk_verified_domains", "sk_devices", "sk_settings", "sk_settings_history",
  "sk_approved_senders", "sk_audit_log", "sk_event_categories", "sk_form_definitions", "sk_command_templates",
  "sk_report_templates", "sk_checkpoints", "sk_routes", "sk_route_points", "sk_patrol_schedules", "sk_duties",
  "sk_patrols", "sk_scans", "sk_email_inbox", "sk_awizacje", "sk_vehicle_movements", "sk_fire_alarms",
  "sk_incidents", "sk_duty_book", "sk_keys", "sk_key_loans", "sk_sos", "sk_messages", "sk_attachments",
  "sk_commands", "sk_command_events", "sk_command_recurring", "sk_procedures", "sk_procedure_versions",
  "sk_procedure_acks",
];

async function sha256Hex(data: Uint8Array<ArrayBuffer>) {
  const d = await crypto.subtle.digest("SHA-256", data);
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Dozwolona tylko metoda POST" }, 405);
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return json({ error: "Brak zalogowania" }, 401);
  const { action = "ping" } = await req.json().catch(() => ({}));

  const url = Deno.env.get("SUPABASE_URL")!;
  const asCaller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: authHeader } }, auth: { persistSession: false },
  });
  const { data: diag, error: authErr } = await asCaller.rpc("sk_admin_diagnostics");
  if (authErr) return json({ error: authErr.message }, 403);
  const { data: { user } } = await asCaller.auth.getUser();
  if (action === "ping") return json({ ok: true, edge: "admin-backup", server_time: diag?.server_time });
  if (action !== "backup") return json({ error: "Nieznana akcja" }, 400);

  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const dump: Record<string, unknown[]> = {};
  const counts: Record<string, number> = {};
  for (const t of TABLES) {
    const rows: unknown[] = [];
    for (let from = 0; ; from += 1000) {
      const { data, error } = await admin.from(t).select("*").range(from, from + 999);
      if (error) return json({ error: `Tabela ${t}: ${error.message}` }, 500);
      rows.push(...(data ?? []));
      if (!data || data.length < 1000) break;
    }
    dump[t] = rows; counts[t] = rows.length;
  }
  const payload: Uint8Array<ArrayBuffer> = new TextEncoder().encode(JSON.stringify({
    format: "renger-backup-1", created_at: new Date().toISOString(), created_by: user?.email, schema: diag?.schema, tables: dump,
  }));
  const gz = new Uint8Array(await new Response(new Blob([payload]).stream().pipeThrough(new CompressionStream("gzip"))).arrayBuffer());
  const hash = await sha256Hex(gz);
  const stamp = new Date().toISOString().replace(/[:.]/g, "-");
  const path = `${stamp.slice(0, 7)}/renger_kopia_${stamp}.json.gz`;
  const { error: upErr } = await admin.storage.from("sk-backups").upload(path, gz, { contentType: "application/gzip", upsert: false });
  if (upErr) return json({ error: "Zapis kopii: " + upErr.message }, 500);
  const { data: row, error: insErr } = await admin.from("sk_backups").insert({
    kind: "dane", storage_path: path, size_bytes: gz.byteLength, sha256: hash, tables: counts, created_by: user?.id,
  }).select("id").single();
  if (insErr) return json({ error: "Rejestr kopii: " + insErr.message }, 500);
  await admin.rpc("sk_audit", { p_action: "backup.created", p_target_type: "backup", p_target_id: row.id, p_details: { path, sha256: hash, by: user?.email } });
  return json({ ok: true, id: row.id, path, sha256: hash, size_bytes: gz.byteLength, tables: counts });
});
