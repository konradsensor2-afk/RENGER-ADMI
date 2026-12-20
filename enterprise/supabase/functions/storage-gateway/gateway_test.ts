// Testy integracyjne storage-gateway: PRAWDZIWA baza PostgreSQL (migracje 0001–0006, RLS, role)
// + prawdziwe magazyny: emulator S3 z weryfikacją podpisu (moto, IAM), Azurite (Azure Blob, Shared Key),
// RENGER Storage Agent (NAS / dysk lokalny). Uruchomienie: run_gateway_tests.sh
import postgres from "npm:postgres@3.4.5";
import { ok as assert, deepStrictEqual as assertEquals } from "node:assert/strict";
import { handle, Deps, runMigration, maintenance } from "./gateway.ts";
import { AgentAdapter, signV4, sha256Hex, adapterFor, testTarget, Target } from "./adapters.ts";

const sql = postgres({ host: Deno.env.get("PGHOST") ?? "localhost", port: Number(Deno.env.get("PGPORT") ?? 5432),
  user: Deno.env.get("PGUSER") ?? "postgres", database: Deno.env.get("TEST_DB")!, max: 4, onnotice: () => {} });
const ENV: Record<string, string> = {
  RENGER_SECRET_S3T_ACCESS_KEY_ID: Deno.env.get("S3_KEY_ID")!, RENGER_SECRET_S3T_SECRET_ACCESS_KEY: Deno.env.get("S3_SECRET")!,
  RENGER_SECRET_S3BAD_ACCESS_KEY_ID: Deno.env.get("S3_KEY_ID")!, RENGER_SECRET_S3BAD_SECRET_ACCESS_KEY: "zly-klucz-zly-klucz-zly-klucz-123",
  RENGER_SECRET_AZT_ACCOUNT_KEY: "Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw==",
  RENGER_SECRET_NAS_AGENT_KEY: Deno.env.get("AGENT_KEY")!,
};
const env = (n: string) => ENV[n];

async function claims(email: string, aal = "aal2") {
  const [{ id }] = await sql`select id from auth.users where email = ${email}`;
  const now = Math.floor(Date.now() / 1000);
  return JSON.stringify({ sub: id, role: "authenticated", aal, iat: now - 5,
    amr: aal === "aal2" ? [{ method: "password", timestamp: now - 600 }, { method: "totp", timestamp: now - 30 }] : [{ method: "password", timestamp: now - 60 }] });
}
// Wywołanie funkcji SQL jak PostgREST: rola + claims w transakcji, argumenty nazwane z rzutowaniem typów
async function call(fn: string, args: Record<string, unknown>, role: string, claimJson: string) {
  const meta = await sql`select a.n as name, format_type(a.t, null) as type, format_type(p.prorettype, null) as ret
      from pg_proc p, unnest(p.proargnames, p.proargtypes::oid[]) with ordinality a(n, t, i)
     where p.proname = ${fn} and p.pronamespace = 'public'::regnamespace`;
  const ret = meta[0]?.ret ?? (await sql`select format_type(prorettype,null) r from pg_proc where proname=${fn}`)[0].r;
  const names = Object.keys(args);
  const parts = names.map((n, i) => `${n} => $${i + 1}::${meta.find((m) => m.name === n)!.type}`);
  const vals = names.map((n) => args[n]); // obiekty: postgres.js serializuje je sam dla typu jsonb
  return await sql.begin(async (tx) => {
    await tx.unsafe(`select set_config('request.jwt.claims', $1, true)`, [claimJson]);
    await tx.unsafe(`set local role ${role}`);
    const q = `select ${ret === "void" ? "null" : "to_jsonb(public." + fn + "(" + parts.join(", ") + "))"} as v` +
      (ret === "void" ? `, public.${fn}(${parts.join(", ")})` : "");
    const r = await tx.unsafe(q, vals as never[]);
    return r[0].v;
  });
}
function deps(email: string, extra: Partial<Deps> = {}): Deps {
  let c: string | null = null;
  return {
    env,
    asCaller: async (fn, a) => call(fn, a, "authenticated", c ??= await claims(email)),
    asService: async (fn, a) => call(fn, a, "service_role", '{"role":"service_role"}'),
    serviceTarget: async (id) => (await sql`select id::text, kind, config, secret_ref from public.sk_storage_targets where id::text = ${id}`)[0] as Target ?? null,
    isServiceCall: (r) => r.headers.get("x-renger-maintenance-key") === "k".repeat(40),
    ...extra,
  };
}
const req = (op: string, q: Record<string, string>, init: RequestInit = {}) =>
  new Request(`http://gw/storage-gateway?${new URLSearchParams({ op, ...q })}`, { ...init, headers: { authorization: "Bearer test", ...(init.headers ?? {}) } });

const S3 = Deno.env.get("S3_ENDPOINT")!, AZ = Deno.env.get("AZ_ENDPOINT")!, AG = Deno.env.get("AGENT_URL")!;
const uid = async (e: string) => (await sql`select id::text from auth.users where email=${e}`)[0].id as string;
let t: Record<string, string> = {};

Deno.test("00 przygotowanie: magazyny przez RPC Administrator Studio", async () => {
  const adm = deps("adam@sk.test");
  t.s3 = await adm.asCaller("sk_admin_upsert_storage_target", { p: { name: "S3 test", kind: "s3", config: { bucket: "renger-test", region: "eu-central-1", endpoint: S3 }, secret_ref: "S3T" } }) as string;
  t.s3bad = await adm.asCaller("sk_admin_upsert_storage_target", { p: { name: "S3 zły klucz", kind: "s3", config: { bucket: "renger-test", region: "eu-central-1", endpoint: S3 }, secret_ref: "S3BAD" } }) as string;
  t.az = await adm.asCaller("sk_admin_upsert_storage_target", { p: { name: "Azure test", kind: "azure_blob", config: { account: "devstoreaccount1", container: "renger-test", endpoint: AZ }, secret_ref: "AZT" } }) as string;
  t.nas = await adm.asCaller("sk_admin_upsert_storage_target", { p: { name: "NAS test", kind: "smb_nas", config: { agent_url: AG }, secret_ref: "NAS" } }) as string;
  await adm.asCaller("sk_admin_set_route", { p_category: "incident_photos", p_target: t.nas, p_retention_days: null, p_archive_target: null, p_migrate: false });
  await adm.asCaller("sk_admin_set_route", { p_category: "anpr_photos", p_target: t.s3, p_retention_days: 30, p_archive_target: null, p_migrate: false });
  await adm.asCaller("sk_admin_set_route", { p_category: "pdf_documents", p_target: t.az, p_retention_days: null, p_archive_target: null, p_migrate: false });
  await adm.asCaller("sk_admin_set_route", { p_category: "backups", p_target: t.nas, p_retention_days: null, p_archive_target: null, p_migrate: false });
});

Deno.test("01 podpis AWS SigV4 – wektor testowy z dokumentacji AWS (GET Object)", async () => {
  const auth = await signV4({ method: "GET", url: new URL("https://examplebucket.s3.amazonaws.com/test.txt"),
    headers: { host: "examplebucket.s3.amazonaws.com", range: "bytes=0-9", "x-amz-content-sha256": await sha256Hex(""), "x-amz-date": "20130524T000000Z" },
    payloadHash: await sha256Hex(""), accessKeyId: "AKIAIOSFODNN7EXAMPLE", secretAccessKey: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY",
    region: "us-east-1", amzDate: "20130524T000000Z" });
  assert(auth.endsWith("Signature=f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41"), auth);
});

for (const [name, key] of [["S3 (emulator z weryfikacją IAM/SigV4)", "s3"], ["Azure Blob (Azurite, Shared Key)", "az"], ["NAS / SMB przez Storage Agent", "nas"]] as const) {
  Deno.test(`02 test magazynu z Administrator Studio: ${name}`, async () => {
    const r = await handle(new Request("http://gw/?op=test", { method: "POST", headers: { authorization: "Bearer x" }, body: JSON.stringify({ target_id: t[key] }) }), deps("adam@sk.test"));
    const j = await r.json();
    assertEquals(r.status, 200, JSON.stringify(j));
    assert(j.ok, JSON.stringify(j));
    assertEquals([j.write, j.read, j.integrity, j.delete], [true, true, true, true]);
    assertEquals(j.private, true, "magazyn nie może udostępniać plików bez podpisu");
    const [h] = await sql`select online from public.sk_storage_health where target_id::text = ${t[key]}`;
    assertEquals(h.online, true);
  });
}

Deno.test("03 test magazynu ze złym kluczem: offline + wpis w historii błędów", async () => {
  const r = await handle(new Request("http://gw/?op=test", { method: "POST", headers: { authorization: "Bearer x" }, body: JSON.stringify({ target_id: t.s3bad }) }), deps("adam@sk.test"));
  const j = await r.json();
  assertEquals(j.ok, false); assert(String(j.error).includes("403"), j.error);
  const [e] = await sql`select count(*)::int n from public.sk_server_events where target_id::text = ${t.s3bad} and level='error'`;
  assertEquals(e.n, 1);
});

Deno.test("04 test magazynu przez ochronę – brak uprawnień", async () => {
  const r = await handle(new Request("http://gw/?op=test", { method: "POST", headers: { authorization: "Bearer x" }, body: JSON.stringify({ target_id: t.s3 }) }), deps("och@sk.test"));
  assertEquals(r.status, 403); await r.body?.cancel();
});

Deno.test("05 zdjęcie incydentu → NAS: zapis, deduplikacja z kolejki offline, odczyt z SHA256", async () => {
  const p = await uid("pat@sk.test"); const key = `${p}/incydenty/2026-12-20/zdj1.jpg`;
  const img = new TextEncoder().encode("JPEG-dane-testowe-incydent");
  const sha = await sha256Hex(img);
  const r1 = await handle(req("put", { category: "incident_photos", key }, { method: "PUT", body: img, headers: { "content-type": "image/jpeg", "x-content-sha256": sha } }), deps("pat@sk.test"));
  const j1 = await r1.json(); assertEquals(r1.status, 200, JSON.stringify(j1)); assertEquals(j1.duplicate, false);
  const r2 = await handle(req("put", { category: "incident_photos", key }, { method: "PUT", body: img, headers: { "content-type": "image/jpeg" } }), deps("pat@sk.test"));
  assertEquals((await r2.json()).duplicate, true);
  assertEquals((await sql`select count(*)::int n from public.sk_objects where object_key=${key}`)[0].n, 1);
  // plik fizycznie na „NAS” (katalog agenta)
  assertEquals(await Deno.readFile(`${Deno.env.get("AGENT_ROOT")}/${key}`), img);
  const g = await handle(req("get", { category: "incident_photos", key }), deps("och@sk.test"));
  assertEquals(g.status, 200); assertEquals(g.headers.get("x-content-sha256"), sha);
  assertEquals(new Uint8Array(await g.arrayBuffer()), img);
});

Deno.test("06 uszkodzenie w transmisji wykryte (zła suma SHA256)", async () => {
  const key = `${await uid("pat@sk.test")}/incydenty/zdj2.jpg`;
  const r = await handle(req("put", { category: "incident_photos", key }, { method: "PUT", body: new TextEncoder().encode("abc"), headers: { "content-type": "image/jpeg", "x-content-sha256": "0".repeat(64) } }), deps("pat@sk.test"));
  assertEquals(r.status, 422); await r.body?.cancel();
});

Deno.test("07 zdjęcie ANPR → S3: bez zgody odrzucone, ze zgodą zapisane", async () => {
  const key = `${await uid("pat@sk.test")}/anpr/KR12345.jpg`;
  const img = new TextEncoder().encode("JPEG-tablica");
  const r0 = await handle(req("put", { category: "anpr_photos", key }, { method: "PUT", body: img, headers: { "content-type": "image/jpeg" } }), deps("pat@sk.test"));
  assertEquals(r0.status, 403); assert((await r0.json()).error.includes("zgody"));
  const r1 = await handle(req("put", { category: "anpr_photos", key, consent: "1" }, { method: "PUT", body: img, headers: { "content-type": "image/jpeg" } }), deps("pat@sk.test"));
  assertEquals(r1.status, 200, await r1.clone().text()); await r1.body?.cancel();
  const [o] = await sql`select t.name, o.expires_at is not null as exp from public.sk_objects o join public.sk_storage_targets t on t.id=o.target_id where object_key=${key}`;
  assertEquals([o.name, o.exp], ["S3 test", true]);
});

Deno.test("08 dokument PDF → Azure: zapis przez Komendanta, odczyt przez ochronę, blokada dla patrolu", async () => {
  const key = `${await uid("kom@sk.test")}/procedury/p1_v1.pdf`;
  const pdf = new TextEncoder().encode("%PDF-1.4 test");
  const r = await handle(req("put", { category: "pdf_documents", key }, { method: "PUT", body: pdf, headers: { "content-type": "application/pdf" } }), deps("kom@sk.test"));
  assertEquals(r.status, 200, await r.clone().text()); await r.body?.cancel();
  const g = await handle(req("get", { category: "pdf_documents", key }), deps("och@sk.test"));
  assertEquals(new Uint8Array(await g.arrayBuffer()), pdf);
  const g2 = await handle(req("get", { category: "pdf_documents", key }), deps("pat2@sk.test"));
  assertEquals(g2.status, 403); await g2.body?.cancel();
  const bad = await handle(req("put", { category: "pdf_documents", key: `${await uid("kom@sk.test")}/x.exe` }, { method: "PUT", body: pdf, headers: { "content-type": "application/x-msdownload" } }), deps("kom@sk.test"));
  assertEquals(bad.status, 415); await bad.body?.cancel();
});

Deno.test("09 ścieżka poza katalog i brak logowania odrzucone", async () => {
  const r = await handle(req("put", { category: "incident_photos", key: "../etc/passwd" }, { method: "PUT", body: new Uint8Array([1]), headers: { "content-type": "image/jpeg" } }), deps("pat@sk.test"));
  assertEquals(r.status, 400); await r.body?.cancel();
  const r2 = await handle(new Request("http://gw/?op=get&category=incident_photos&key=a/b.jpg"), deps("pat@sk.test"));
  assertEquals(r2.status, 401); await r2.body?.cancel();
});

Deno.test("10 Storage Agent odrzuca żądanie bez podpisu, z błędnym kluczem i powtórzone", async () => {
  const k = `${await uid("pat@sk.test")}/incydenty/2026-12-20/zdj1.jpg`;
  const plain = await fetch(`${AG}/v1/o/${k}`); assertEquals(plain.status, 401); await plain.body?.cancel();
  const bad = new AgentAdapter({ id: "x", kind: "smb_nas", config: { agent_url: AG }, secret_ref: "ZLY" }, (n) => n.includes("ZLY") ? "z".repeat(40) : undefined);
  let err = ""; try { await bad.get(k); } catch (e) { err = (e as Error).message; }
  assert(err.includes("401"), err);
  // powtórzenie identycznego podpisanego żądania
  let captured: Request | null = null;
  const good = new AgentAdapter({ id: "x", kind: "smb_nas", config: { agent_url: AG }, secret_ref: "NAS" }, env,
    (async (u: string | URL | Request, i?: RequestInit) => { captured = new Request(u, i); return fetch(captured.clone()); }) as typeof fetch);
  await good.exists(k);
  const replay = await fetch(captured!); assertEquals(replay.status, 401); await replay.body?.cancel();
});

Deno.test("11 migracja NAS → Azure z weryfikacją SHA256 i przełączeniem trasy", async () => {
  const adm = deps("adam@sk.test");
  const mid = await adm.asCaller("sk_admin_set_route", { p_category: "incident_photos", p_target: t.az, p_retention_days: null, p_archive_target: null, p_migrate: true }) as string;
  assert(mid, "powinna powstać migracja");
  const res = await runMigration(adm, mid);
  assertEquals([res.copied, res.failed, res.status], [1, 0, "done"]);
  const [r] = await sql`select target_id::text from public.sk_storage_routes where category='incident_photos'`;
  assertEquals(r.target_id, t.az);
  // odczyt po migracji – z nowego magazynu, ta sama suma
  const key = `${await uid("pat@sk.test")}/incydenty/2026-12-20/zdj1.jpg`;
  const g = await handle(req("get", { category: "incident_photos", key }), deps("och@sk.test"));
  assertEquals(g.status, 200); assertEquals(new TextDecoder().decode(await g.arrayBuffer()), "JPEG-dane-testowe-incydent");
});

Deno.test("12 zadanie okresowe: stan magazynów, retencja (RODO), kopia z harmonogramu na NAS z rotacją", async () => {
  const adm = deps("adam@sk.test", { dumpTables: async () => ({ tables: { sk_profiles: [{ email: "x@sk.test" }] }, counts: { sk_profiles: 1 } }) });
  await adm.asCaller("sk_admin_set_backup_schedule", { p: { enabled: true, frequency: "hourly", keep_last: 1 } });
  // plik ANPR po terminie
  await sql`update public.sk_objects set expires_at = now() - interval '1 minute' where category='anpr_photos'`;
  const denied = await handle(new Request("http://gw/?op=maintenance", { method: "POST" }), adm);
  assertEquals(denied.status, 403); await denied.body?.cancel();
  const out = await maintenance(adm) as { purged: number; backup: { ok: boolean; key: string } };
  assertEquals(out.purged, 1);
  assert(out.backup?.ok, JSON.stringify(out.backup));
  assert((await Deno.stat(`${Deno.env.get("AGENT_ROOT")}/${out.backup.key}`)).isFile, "kopia na NAS");
  // druga kopia (po godzinie) – rotacja zostawia 1
  await sql`update public.sk_backup_schedule set last_run_at = now() - interval '2 hours'`;
  const out2 = await maintenance(adm) as { backup: { ok: boolean; rotated: number } };
  assertEquals([out2.backup.ok, out2.backup.rotated], [true, 1]);
  let gone = false; try { await Deno.stat(`${Deno.env.get("AGENT_ROOT")}/${out.backup.key}`); } catch { gone = true; }
  assert(gone, "stara kopia usunięta z magazynu");
  const [s] = await sql`select count(*)::int n from public.sk_storage_health where online`;
  assert(s.n >= 3);
});

Deno.test("13 usunięcie pliku: tylko Super Admin z 2FA", async () => {
  const key = `${await uid("kom@sk.test")}/procedury/p1_v1.pdf`;
  const r0 = await handle(req("delete", { category: "pdf_documents", key }, { method: "POST" }), deps("kom@sk.test"));
  assertEquals(r0.status, 403); await r0.body?.cancel();
  const r1 = await handle(req("delete", { category: "pdf_documents", key }, { method: "POST" }), deps("adam@sk.test"));
  assertEquals(r1.status, 200); await r1.body?.cancel();
  const a = adapterFor((await deps("adam@sk.test").serviceTarget(t.az))!, env);
  assertEquals(await a.exists(key), false);
  const res = await testTarget(a); assert(res.ok);
  await sql.end();
});
