// SK NEXILIS · RENGER RC 1.3 · storage-gateway – logika (testowalna bez Supabase).
// Aplikacje (Windows, Android, web) zapisują i czytają pliki WYŁĄCZNIE przez tę funkcję.
// Uprawnienia sprawdza baza (sk_storage_authorize z tokenem użytkownika), a dane dostępowe
// do NAS / S3 / R2 / Azure zna tylko serwer.
//
//  PUT  ?op=put&category=..&key=..[&consent=1]   body = plik, nagłówek x-content-sha256 (opcjonalny)
//  GET  ?op=get&category=..&key=..
//  POST ?op=delete&category=..&key=..
//  POST ?op=test        {target_id}       – Super Admin z 2FA: zapis/odczyt/uprawnienia/usunięcie/miejsce
//  POST ?op=maintenance                   – harmonogram (klucz serwisowy): stan magazynów, migracje, retencja
import { adapterFor, sha256Hex, StorageError, Target, testTarget, Env } from "./adapters.ts";

export const MAX_BYTES = 160 * 1024 * 1024;
const MIME_OK = /^(image\/(jpeg|png|webp)|application\/(pdf|gzip|json|vnd\.android\.package-archive)|text\/(plain|csv))$/;

export type Rpc = (fn: string, args: Record<string, unknown>) => Promise<unknown>;
export type Deps = {
  asCaller: Rpc;                // wywołanie RPC z tokenem użytkownika (RLS, auth.uid())
  asService: Rpc;               // wywołanie RPC z kluczem serwisowym (tylko po autoryzacji)
  serviceTarget: (id: string) => Promise<Target | null>;
  env: Env;
  // deno-lint-ignore no-explicit-any
  supabase?: any; supabaseUrl?: string; fetchFn?: typeof fetch;
  isServiceCall?: (req: Request) => boolean;
  /** Zrzut tabel do kopii z harmonogramu (JSON); w index.ts przez klienta serwisowego */
  dumpTables?: () => Promise<{ tables: Record<string, unknown[]>; counts: Record<string, number> }>;
};

const cors = (env: Env) => ({
  "Access-Control-Allow-Origin": env("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-content-sha256, x-idempotency-key",
  "Access-Control-Allow-Methods": "GET, PUT, POST, OPTIONS",
});

function pgError(e: unknown): StorageError {
  const m = (e as { message?: string })?.message ?? String(e);
  const code = (e as { code?: string })?.code;
  if (code === "42501" || /uprawnie|wymagan|zgody|własnym|Super Admin|2FA/i.test(m)) return new StorageError(m, 403);
  if (code === "P0002" || /nie istnieje/i.test(m)) return new StorageError(m, 404);
  return new StorageError(m, 400);
}

export async function handle(req: Request, d: Deps): Promise<Response> {
  const h = cors(d.env);
  const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...h, "Content-Type": "application/json" } });
  if (req.method === "OPTIONS") return new Response("ok", { headers: h });
  const u = new URL(req.url);
  const op = u.searchParams.get("op") ?? "";
  try {
    if (op === "maintenance") {
      if (!d.isServiceCall?.(req)) return json({ error: "Tylko harmonogram serwera" }, 403);
      return json(await maintenance(d));
    }
    if (!(req.headers.get("authorization") ?? "").startsWith("Bearer ")) return json({ error: "Brak zalogowania" }, 401);

    if (op === "test") {
      // sprawdzenie Super Admina z 2FA po stronie bazy
      await d.asCaller("sk_admin_infra_status", {}).catch((e) => { throw pgError(e); });
      const { target_id } = await req.json().catch(() => ({}));
      const t = await d.serviceTarget(String(target_id ?? ""));
      if (!t) return json({ error: "Nie ma takiego magazynu" }, 404);
      const res = await testTarget(adapterFor(t, d.env, d), d.fetchFn ?? fetch);
      await d.asService("sk_storage_report_health", { p: { target_id: t.id, online: !!res.ok, latency_ms: res.latency_ms,
        free_bytes: res.free_bytes ?? null, total_bytes: res.total_bytes ?? null, test: res, error: res.ok ? null : (res.error ?? "Test nieudany") } });
      return json(res);
    }

    const category = u.searchParams.get("category") ?? "";
    const key = u.searchParams.get("key") ?? "";
    if (!["put", "get", "delete"].includes(op)) return json({ error: "Nieznana operacja" }, 400);
    if (op === "put" && req.method !== "PUT" && req.method !== "POST") return json({ error: "Zapis: metoda PUT" }, 405);
    const auth = await d.asCaller("sk_storage_authorize", { p_category: category, p_key: key, p_op: op,
      p_consent: u.searchParams.get("consent") === "1" }).catch((e) => { throw pgError(e); }) as
      { target: Target & { enabled: boolean }; existing: { sha256: string; size_bytes: number; mime_type: string } | null; user_id: string };
    if (!auth?.target) throw new StorageError("Brak magazynu dla kategorii", 500);
    if (!auth.target.enabled && op === "put") throw new StorageError("Magazyn jest wyłączony", 503);
    // pełne dane magazynu (secret_ref) pobiera serwer – odpowiedź do klienta nigdy ich nie zawiera
    const target = await d.serviceTarget(auth.target.id);
    if (!target) throw new StorageError("Brak magazynu", 500);
    const a = adapterFor(target, d.env, d);

    if (op === "put") {
      const len = Number(req.headers.get("content-length") ?? "0");
      if (len > MAX_BYTES) return json({ error: "Plik za duży (limit 160 MB)" }, 413);
      const body = new Uint8Array(await req.arrayBuffer());
      if (body.length === 0) return json({ error: "Pusty plik" }, 400);
      if (body.length > MAX_BYTES) return json({ error: "Plik za duży (limit 160 MB)" }, 413);
      const mime = (req.headers.get("content-type") ?? "application/octet-stream").split(";")[0].trim().toLowerCase();
      if (!MIME_OK.test(mime)) return json({ error: `Niedozwolony typ pliku: ${mime}` }, 415);
      const sha = await sha256Hex(body);
      const claimed = req.headers.get("x-content-sha256");
      if (claimed && claimed.toLowerCase() !== sha) return json({ error: "Suma kontrolna nie zgadza się – plik uszkodzony w transmisji" }, 422);
      // ponowienie z kolejki offline: ten sam plik już jest → bez drugiego zapisu
      if (auth.existing && auth.existing.sha256 === sha) return json({ ok: true, duplicate: true, sha256: sha });
      await a.put(key, body, mime);
      // weryfikacja zapisu: odczyt kontrolny i porównanie SHA256 przed rejestracją
      const back = await a.get(key);
      if ((await sha256Hex(back.body)) !== sha) {
        await d.asService("sk_server_event", { p_level: "error", p_source: "storage", p_message: "Zapis niezweryfikowany (SHA256)", p_target: target.id, p_details: { category, key } });
        throw new StorageError("Magazyn zwrócił inne dane niż zapisane – zapis odrzucony", 502);
      }
      const reg = await d.asService("sk_storage_register", { p: { category, key, target_id: target.id, sha256: sha,
        size_bytes: body.length, mime_type: mime, user_id: auth.user_id } }) as { duplicate: boolean };
      return json({ ok: true, duplicate: !!reg?.duplicate, sha256: sha, size_bytes: body.length });
    }
    if (op === "get") {
      const f = await a.get(key);
      const sha = await sha256Hex(f.body);
      if (auth.existing && auth.existing.sha256 !== sha) {
        await d.asService("sk_server_event", { p_level: "error", p_source: "storage", p_message: "Niezgodność SHA256 przy odczycie", p_target: target.id, p_details: { category, key } });
        throw new StorageError("Plik w magazynie jest uszkodzony lub zmieniony (SHA256)", 502);
      }
      return new Response(f.body as BodyInit, { headers: { ...h, "Content-Type": auth.existing?.mime_type ?? f.mime,
        "Cache-Control": "private, no-store", "X-Content-SHA256": sha, "Content-Disposition": `inline; filename="${key.split("/").pop()}"` } });
    }
    // delete
    await a.delete(key);
    await d.asService("sk_storage_mark_deleted", { p_category: category, p_key: key });
    return json({ ok: true });
  } catch (e) {
    const s = e instanceof StorageError ? e.status : 500;
    return json({ error: (e as Error).message }, s);
  }
}

/** Zadanie okresowe: stan magazynów, kolejne partie migracji, usuwanie plików po terminie retencji. */
export async function maintenance(d: Deps) {
  const out: Record<string, unknown> = { health: [], migrations: [], purged: 0 };
  const status = await d.asService("sk_maintenance_targets", {}) as { targets: Target[]; migrations: string[]; backup_due: boolean };
  if (status.backup_due && d.dumpTables) out.backup = await scheduledBackup(d);
  for (const t of status.targets ?? []) {
    const t0 = performance.now();
    try {
      const h = await adapterFor(t, d.env, d).health();
      await d.asService("sk_storage_report_health", { p: { target_id: t.id, online: true, latency_ms: Math.round(performance.now() - t0), ...h } });
      (out.health as unknown[]).push({ id: t.id, online: true });
    } catch (e) {
      await d.asService("sk_storage_report_health", { p: { target_id: t.id, online: false, error: (e as Error).message } });
      (out.health as unknown[]).push({ id: t.id, online: false });
    }
  }
  for (const mid of status.migrations ?? []) {
    (out.migrations as unknown[]).push(await runMigration(d, mid));
  }
  const expired = await d.asService("sk_storage_expired", { p_limit: 200 }) as { category: string; key: string; target: Target }[];
  for (const x of expired ?? []) {
    try {
      const t = await d.serviceTarget(x.target.id); if (!t) continue;
      await adapterFor(t, d.env, d).delete(x.key);
      await d.asService("sk_storage_mark_deleted", { p_category: x.category, p_key: x.key });
      out.purged = (out.purged as number) + 1;
    } catch (e) {
      await d.asService("sk_server_event", { p_level: "error", p_source: "retention", p_message: (e as Error).message, p_target: x.target.id, p_details: { key: x.key } });
    }
  }
  return out;
}

/** Kopiuje partię plików, weryfikuje SHA256 w nowym magazynie, przełącza trasę po pełnym sukcesie. */
export async function runMigration(d: Deps, migrationId: string, maxBatches = 20) {
  let copied = 0, failed = 0;
  for (let i = 0; i < maxBatches; i++) {
    const b = await d.asService("sk_storage_migration_batch", { p_migration: migrationId, p_limit: 50 }) as
      { active: boolean; from: Target; to: Target; items: { key: string; sha256: string; mime_type: string }[] };
    if (!b?.active || !b.items?.length) break;
    const src = adapterFor((await d.serviceTarget(b.from.id))!, d.env, d);
    const dst = adapterFor((await d.serviceTarget(b.to.id))!, d.env, d);
    let progressed = false;
    for (const it of b.items) {
      try {
        const f = await src.get(it.key);
        await dst.put(it.key, f.body, it.mime_type ?? f.mime);
        const back = await dst.get(it.key);
        const sha = await sha256Hex(back.body);
        await d.asService("sk_storage_migration_item", { p_migration: migrationId, p_key: it.key, p_sha256: sha, p_ok: true, p_error: null });
        if (sha === it.sha256) { copied++; progressed = true; } else failed++;
      } catch (e) {
        failed++;
        await d.asService("sk_storage_migration_item", { p_migration: migrationId, p_key: it.key, p_sha256: "", p_ok: false, p_error: (e as Error).message });
      }
    }
    if (!progressed) break; // tylko błędy w partii – nie zapętlaj się
  }
  const fin = await d.asService("sk_storage_migration_finish", { p_migration: migrationId }) as { left: number; status: string };
  return { id: migrationId, copied, failed, ...fin };
}

/** Kopia z harmonogramu: JSON.gz + SHA256 do magazynu kategorii „Kopie zapasowe”, rotacja wg keep_last. */
export async function scheduledBackup(d: Deps) {
  try {
    const { tables, counts } = await d.dumpTables!();
    const payload = new TextEncoder().encode(JSON.stringify({ format: "renger-backup-1", created_at: new Date().toISOString(),
      created_by: "harmonogram", tables }));
    const gz = new Uint8Array(await new Response(new Blob([payload]).stream().pipeThrough(new CompressionStream("gzip"))).arrayBuffer());
    const sha = await sha256Hex(gz);
    const stamp = new Date().toISOString().replace(/[:.]/g, "-");
    const key = `harmonogram/${stamp.slice(0, 7)}/renger_kopia_${stamp}.json.gz`;
    const route = await d.asService("sk_backup_target", {}) as Target;
    const a = adapterFor((await d.serviceTarget(route.id))!, d.env, d);
    await a.put(key, gz, "application/gzip");
    if ((await sha256Hex((await a.get(key)).body)) !== sha) throw new Error("Kopia zapisana niepoprawnie (SHA256)");
    await d.asService("sk_storage_register", { p: { category: "backups", key, target_id: route.id, sha256: sha, size_bytes: gz.length, mime_type: "application/gzip" } });
    const rec = await d.asService("sk_backup_record", { p: { key, size_bytes: gz.length, sha256: sha, tables: counts } }) as { rotate: string[] };
    for (const old of rec.rotate ?? []) {
      try { await a.delete(old); await d.asService("sk_storage_mark_deleted", { p_category: "backups", p_key: old }); } catch { /* następna rotacja ponowi */ }
    }
    return { ok: true, key, sha256: sha, size_bytes: gz.length, rotated: (rec.rotate ?? []).length };
  } catch (e) {
    await d.asService("sk_backup_failed", { p_error: (e as Error).message });
    return { ok: false, error: (e as Error).message };
  }
}
