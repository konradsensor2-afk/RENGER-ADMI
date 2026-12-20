// Test integracyjny: lokalny serwer IMAP → mail-intake (intake.ts) → prawdziwa funkcja bazy sk_intake_email (PostgreSQL).
// Uruchamia enterprise/supabase/functions/mail-intake/run_integration_test.sh
import { deepStrictEqual as eq, ok } from "node:assert";
import pg from "npm:pg@8";
import { runIntake } from "./intake.ts";

const port = Number(Deno.env.get("IMAP_TEST_PORT"));
const dbUrl = Deno.env.get("TEST_DATABASE_URL");
Deno.test({ name: "IMAP → awizacje (integracja)", ignore: !port || !dbUrl, sanitizeOps: false, sanitizeResources: false, fn: async () => {
  const sql = new pg.Client({ connectionString: dbUrl }); await sql.connect();
  const uploads: string[] = [];
  const admin = {
    rpc: async (fn: string, args: { p: unknown }) => {
      const r = await sql.query(`select public.${fn}($1::jsonb) as r`, [JSON.stringify(args.p)]);
      return { data: r.rows[0].r, error: null };
    },
    storage: { from: () => ({ upload: async (path: string) => { uploads.push(path); return { error: null }; } }) },
  } as never;
  Deno.env.set("RENGER_IMAP_PASSWORD", "haslo-testowe");
  const cfg = { host: "127.0.0.1", port, tls: false, mailbox: "INBOX", user: "ochrona@sknexilis.test", authserv_id: "mx.sknexilis.test" };
  const s1 = await runIntake(admin, cfg);
  eq(s1.errors, []);
  eq({ processed: s1.processed, accepted: s1.accepted, rejected: s1.rejected, duplicates: s1.duplicates, needs_review: s1.needs_review },
     { processed: 5, accepted: 2, rejected: 2, duplicates: 1, needs_review: 1 });
  eq(uploads.length, 1); ok(uploads[0].endsWith("/awizacja.pdf"));
  const aw = await sql.query("select a.plates, a.company, a.persons, a.kind, a.needs_review, i.message_id, jsonb_array_length(i.attachments) att from sk_awizacje a join sk_email_inbox i on i.id = a.email_id order by i.message_id");
  eq(aw.rows[0].plates, ["SK12345"]); eq(aw.rows[0].company, "Transport Testowy"); eq(aw.rows[0].kind, "dostawa");
  eq(aw.rows[0].persons, [{ name: "Jan Testowy", pass: "P-1" }]); eq(aw.rows[0].att, 1); eq(aw.rows[0].needs_review, false);
  eq(aw.rows[1].needs_review, true);
  const rej = await sql.query("select message_id, reject_reason from sk_email_inbox where not accepted order by message_id");
  eq(rej.rows.map((r: { message_id: string }) => r.message_id), ["<m2@test>", "<m3@test>"]);
  ok(/weryfikacji/.test(rej.rows[0].reject_reason)); ok(/spoza listy/.test(rej.rows[1].reject_reason));
  // drugi przebieg: wszystko oznaczone jako przeczytane – nic nowego
  const s2 = await runIntake(admin, cfg);
  eq(s2.processed, 0);
  await sql.end();
} });
