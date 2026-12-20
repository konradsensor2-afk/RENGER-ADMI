// SK NEXILIS · RENGER RC 1.3 · Funkcja Edge storage-gateway (Supabase Cloud i Self-Hosted).
// Logika i adaptery: gateway.ts / adapters.ts (testy: gateway_test.ts).
import { createClient } from "npm:@supabase/supabase-js@2";
import { handle } from "./gateway.ts";
import type { Target } from "./adapters.ts";

const url = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin = createClient(url, serviceKey, { auth: { persistSession: false } });

// Tabele objęte kopią z harmonogramu (jak w admin-backup + konfiguracja infrastruktury bez sekretów)
const TABLES = [
  "sk_profiles", "sk_invitations", "sk_verified_domains", "sk_devices", "sk_settings", "sk_settings_history",
  "sk_approved_senders", "sk_audit_log", "sk_event_categories", "sk_form_definitions", "sk_command_templates",
  "sk_report_templates", "sk_checkpoints", "sk_routes", "sk_route_points", "sk_patrol_schedules", "sk_duties",
  "sk_patrols", "sk_scans", "sk_email_inbox", "sk_awizacje", "sk_vehicle_movements", "sk_fire_alarms",
  "sk_incidents", "sk_duty_book", "sk_keys", "sk_key_loans", "sk_sos", "sk_messages", "sk_attachments",
  "sk_commands", "sk_command_events", "sk_command_recurring", "sk_procedures", "sk_procedure_versions",
  "sk_procedure_acks", "sk_infra_profile", "sk_storage_targets", "sk_storage_routes", "sk_objects", "sk_backup_schedule",
];

const unwrap = ({ data, error }: { data: unknown; error: { message: string; code?: string } | null }) => {
  if (error) throw Object.assign(new Error(error.message), { code: error.code });
  return data;
};

Deno.serve((req) => {
  const authHeader = req.headers.get("Authorization") ?? "";
  const asCaller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: authHeader } }, auth: { persistSession: false },
  });
  return handle(req, {
    env: (n) => Deno.env.get(n),
    supabase: admin, supabaseUrl: url,
    asCaller: async (fn, args) => unwrap(await asCaller.rpc(fn, args)),
    asService: async (fn, args) => unwrap(await admin.rpc(fn, args)),
    serviceTarget: async (id) => {
      if (!/^[0-9a-f-]{36}$/.test(id)) return null;
      const { data } = await admin.from("sk_storage_targets").select("id, kind, config, secret_ref").eq("id", id).maybeSingle();
      return (data as Target) ?? null;
    },
    // wywołanie z harmonogramu: nagłówek z kluczem serwisowym (pg_cron + pg_net lub cron serwera)
    isServiceCall: (r) => {
      const k = r.headers.get("x-renger-maintenance-key") ?? "";
      const expected = Deno.env.get("RENGER_MAINTENANCE_KEY") ?? "";
      return expected.length >= 32 && k === expected;
    },
    dumpTables: async () => {
      const tables: Record<string, unknown[]> = {}; const counts: Record<string, number> = {};
      for (const t of TABLES) {
        const rows: unknown[] = [];
        for (let from = 0; ; from += 1000) {
          const { data, error } = await admin.from(t).select("*").range(from, from + 999);
          if (error) throw new Error(`Tabela ${t}: ${error.message}`);
          rows.push(...(data ?? []));
          if (!data || data.length < 1000) break;
        }
        tables[t] = rows; counts[t] = rows.length;
      }
      return { tables, counts };
    },
  });
});
