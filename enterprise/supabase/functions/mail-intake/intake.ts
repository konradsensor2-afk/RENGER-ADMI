// SK NEXILIS · RENGER · rdzeń odbioru poczty (IMAP → parser → sk_intake_email). Testowany w intake_test.ts.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { ImapFlow } from "npm:imapflow@1";
import { simpleParser } from "npm:mailparser@3";
import { extractAddress, parseAuthResults, parseAwizacja } from "./logic.ts";
import { parseForm } from "./formularz.ts";

/** Tekst PDF (formularz firmowy bywa załącznikiem). Błędny PDF nie zatrzymuje odbioru poczty. */
async function pdfText(data: Uint8Array): Promise<string> {
  try { const { extractText } = await import("npm:unpdf@1"); return (await extractText(new Uint8Array(data), { mergePages: true })).text.slice(0, 100000); }
  catch (e) { console.error("PDF", (e as Error).message); return ""; }
}

const MAX_PER_RUN = 25, MAX_PDF = 10 * 1024 * 1024;
export async function sha(s: string) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("").slice(0, 24);
}

export type MailCfg = { host: string; port: number; tls: boolean; mailbox: string; user: string; authserv_id: string;
  /** Serwer Windows: hasło tej skrzynki i lista nadawców (inne wiadomości zostają nietknięte – nieprzeczytane). */
  pass?: string; senders?: string[]; since?: Date };
export async function loadConfig(admin: SupabaseClient): Promise<MailCfg> {
  const { data } = await admin.from("sk_settings").select("value").eq("key", "mail.imap").maybeSingle();
  const v = (data?.value ?? {}) as Record<string, unknown>;
  const cfg = { host: String(v.host ?? ""), port: Number(v.port ?? 993), tls: v.tls !== false, mailbox: String(v.mailbox ?? "INBOX"),
    user: String(v.user ?? ""), authserv_id: String(v.authserv_id ?? "") };
  if (!cfg.host || !cfg.user) throw new Error("Uzupełnij mail.imap (host, user) w Administrator Studio → Konfiguracja");
  if (!Deno.env.get("RENGER_IMAP_PASSWORD")) throw new Error("Brak sekretu RENGER_IMAP_PASSWORD w funkcjach Edge");
  return cfg;
}
export function imapClient(cfg: MailCfg) {
  return new ImapFlow({ host: cfg.host, port: cfg.port, secure: cfg.tls, logger: false,
    auth: { user: cfg.user, pass: cfg.pass ?? Deno.env.get("RENGER_IMAP_PASSWORD")! }, socketTimeout: 30000 });
}

export async function runIntake(admin: SupabaseClient, cfg: MailCfg) {
  const client = imapClient(cfg);
  const summary = { processed: 0, accepted: 0, rejected: 0, duplicates: 0, needs_review: 0, errors: [] as string[], warning: "" };
  if (!cfg.authserv_id) summary.warning = "Brak authserv_id – wiadomości od nadawców z wymaganą weryfikacją będą odrzucane";
  await client.connect();
  const lock = await client.getMailboxLock(cfg.mailbox);
  try {
    const found = new Set<number>();
    const since = cfg.since ? { since: cfg.since } : {};
    for (const q of cfg.senders ? cfg.senders.map((from) => ({ seen: false, from, ...since })) : [{ seen: false, ...since }]) for (const u of (await client.search(q, { uid: true })) || []) found.add(u);
    const uids = [...found].sort((a, b) => a - b).slice(0, MAX_PER_RUN);
    for (const uid of uids) {
      try {
        const msg = await client.fetchOne(String(uid), { source: true }, { uid: true });
        if (!msg || !msg.source) continue;
        const mail = await simpleParser(msg.source);
        const sender = extractAddress(mail.from?.text ?? "");
        const fromDomain = sender.split("@")[1] ?? "";
        const arRaw = mail.headers.get("authentication-results");
        const arList = (Array.isArray(arRaw) ? arRaw : arRaw ? [arRaw] : []).map(String);
        // mailparser łączy powtórzone nagłówki – czytamy też surowe linie, by zachować kolejność
        const rawAr = (mail.headerLines ?? []).filter((h) => h.key === "authentication-results").map((h) => h.line.replace(/^authentication-results:\s*/i, ""));
        const auth = parseAuthResults(rawAr.length ? rawAr : arList, cfg.authserv_id, fromDomain);
        const messageId = mail.messageId || `<uid-${uid}-${await sha(String(msg.source.length) + sender)}@renger>`;
        let form = parseForm(mail.text ?? "");
        for (const a of mail.attachments ?? []) {
          if (form) break;
          if (a.contentType === "application/pdf" && a.size <= MAX_PDF) form = parseForm(await pdfText(a.content));
        }
        const parsed = form ?? parseAwizacja(mail.subject ?? "", mail.text ?? "", mail.date ?? new Date());

        // Załączniki PDF → prywatny magazyn (tylko PDF, max 10 MB)
        const attachments: { path: string; name: string; size: number }[] = [];
        const folder = `inbox/${new Date().toISOString().slice(0, 7)}/${await sha(messageId)}`;
        for (const a of mail.attachments ?? []) {
          if (a.contentType !== "application/pdf" || a.size > MAX_PDF) continue;
          const name = (a.filename || "zalacznik.pdf").replace(/[^\p{L}\p{N}._ -]/gu, "_").slice(0, 100);
          const path = `${folder}/${name}`;
          const { error } = await admin.storage.from("sk-files").upload(path, a.content, { contentType: "application/pdf", upsert: true });
          if (!error) attachments.push({ path, name, size: a.size });
        }
        const { data, error } = await admin.rpc("sk_intake_email", { p: {
          message_id: messageId, sender, subject: mail.subject ?? "", received_at: (mail.date ?? new Date()).toISOString(),
          auth: { spf: auth.spf, dkim: auth.dkim, dmarc: auth.dmarc, aligned: auth.aligned }, parsed, attachments } });
        if (error) throw error;
        summary.processed++;
        if (data?.duplicate) summary.duplicates++;
        else if (data?.accepted) { summary.accepted++; if (data.needs_review) summary.needs_review++; }
        else summary.rejected++;
        await client.messageFlagsAdd(String(uid), ["\\Seen"], { uid: true }); // przetworzona – nie wróci w kolejnym przebiegu
      } catch (e) {
        summary.errors.push(`UID ${uid}: ${(e as Error).message}`);
      }
    }
  } finally {
    lock.release();
    await client.logout().catch(() => {});
  }
  return summary;
}

