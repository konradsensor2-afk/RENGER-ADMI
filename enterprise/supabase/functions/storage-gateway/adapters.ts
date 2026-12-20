// SK NEXILIS · RENGER RC 1.3 · Warstwa integracyjna magazynów plików.
// Jeden interfejs dla: Supabase Storage, Amazon S3, Cloudflare R2, Azure Blob Storage,
// firmowego NAS / SMB i lokalnego magazynu serwera (oba przez RENGER Storage Agent).
//
// Sekrety NIGDY nie pochodzą z bazy. Baza podaje tylko nazwę (secret_ref), a wartości
// są w zmiennych środowiska serwera:
//   RENGER_SECRET_<REF>_ACCESS_KEY_ID / _SECRET_ACCESS_KEY   (S3, R2)
//   RENGER_SECRET_<REF>_ACCOUNT_KEY                          (Azure Blob, klucz konta base64)
//   RENGER_SECRET_<REF>_AGENT_KEY                            (NAS / serwer lokalny)

export type Target = { id: string; kind: string; config: Record<string, string>; secret_ref: string | null };
export type Health = { free_bytes?: number | null; total_bytes?: number | null };

export interface StorageAdapter {
  put(key: string, body: Uint8Array, mime: string): Promise<void>;
  get(key: string): Promise<{ body: Uint8Array; mime: string }>;
  delete(key: string): Promise<void>;
  exists(key: string): Promise<boolean>;
  /** URL obiektu bez podpisu – do testu, że magazyn NIE jest publiczny */
  anonymousUrl(key: string): string | null;
  health(): Promise<Health>;
}

export class StorageError extends Error {
  constructor(message: string, public status = 502) { super(message); }
}

const enc = new TextEncoder();
export const hex = (b: ArrayBuffer | Uint8Array) =>
  [...new Uint8Array(b instanceof Uint8Array ? b : new Uint8Array(b))].map((x) => x.toString(16).padStart(2, "0")).join("");
export async function sha256Hex(data: Uint8Array | string): Promise<string> {
  const d = typeof data === "string" ? enc.encode(data) : data;
  return hex(await crypto.subtle.digest("SHA-256", d as BufferSource));
}
async function hmac(key: Uint8Array | string, data: string): Promise<Uint8Array> {
  const k = await crypto.subtle.importKey("raw", (typeof key === "string" ? enc.encode(key) : key) as BufferSource,
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", k, enc.encode(data)));
}
const b64decode = (s: string) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
const b64encode = (b: Uint8Array) => btoa(String.fromCharCode(...b));

/** Klucz obiektu jest już sprawdzony w bazie; tu dodatkowa obrona przed wyjściem poza katalog. */
export function safeKey(key: string): string {
  if (!/^[A-Za-z0-9][A-Za-z0-9._/-]*$/.test(key) || key.length > 500 || /(^|\/)\.\.?(\/|$)/.test(key) || key.includes("//")) {
    throw new StorageError("Nieprawidłowa nazwa pliku", 400);
  }
  return key;
}
const encodePath = (key: string) => key.split("/").map(encodeURIComponent).join("/");

export type Env = (name: string) => string | undefined;
function secret(env: Env, ref: string | null, suffix: string): string {
  if (!ref) throw new StorageError("Brak nazwy sekretu dla magazynu", 500);
  const v = env(`RENGER_SECRET_${ref}_${suffix}`);
  if (!v) throw new StorageError(`Na serwerze nie ustawiono sekretu RENGER_SECRET_${ref}_${suffix}`, 500);
  return v;
}

// ---------------------------------------------------------------------------
// AWS Signature Version 4 (S3, Cloudflare R2, MinIO i inne zgodne z S3)
// ---------------------------------------------------------------------------
export type SigV4Input = {
  method: string; url: URL; headers: Record<string, string>; payloadHash: string;
  accessKeyId: string; secretAccessKey: string; region: string; service?: string; amzDate: string;
};
export async function signV4(i: SigV4Input): Promise<string> {
  const service = i.service ?? "s3";
  const date = i.amzDate.slice(0, 8);
  const h: Record<string, string> = {};
  for (const [k, v] of Object.entries(i.headers)) h[k.toLowerCase()] = String(v).trim().replace(/\s+/g, " ");
  const signed = Object.keys(h).sort();
  const canonQuery = [...i.url.searchParams.entries()]
    .map(([k, v]) => [encodeRfc3986(k), encodeRfc3986(v)]).sort(([a, x], [b, y]) => a < b ? -1 : a > b ? 1 : x < y ? -1 : 1)
    .map(([k, v]) => `${k}=${v}`).join("&");
  const canonPath = i.url.pathname.split("/").map((s) => encodeRfc3986(decodeURIComponent(s))).join("/");
  const canonical = [i.method, canonPath, canonQuery, signed.map((k) => `${k}:${h[k]}\n`).join(""), signed.join(";"), i.payloadHash].join("\n");
  const scope = `${date}/${i.region}/${service}/aws4_request`;
  const toSign = ["AWS4-HMAC-SHA256", i.amzDate, scope, await sha256Hex(canonical)].join("\n");
  let k = await hmac("AWS4" + i.secretAccessKey, date);
  k = await hmac(k, i.region); k = await hmac(k, service); k = await hmac(k, "aws4_request");
  const sig = hex(await hmac(k, toSign));
  return `AWS4-HMAC-SHA256 Credential=${i.accessKeyId}/${scope}, SignedHeaders=${signed.join(";")}, Signature=${sig}`;
}
const encodeRfc3986 = (s: string) => encodeURIComponent(s).replace(/[!'()*]/g, (c) => "%" + c.charCodeAt(0).toString(16).toUpperCase());

export class S3Adapter implements StorageAdapter {
  private base: URL; private region: string; private bucket: string; private prefix: string; private pathStyle: boolean;
  constructor(private t: Target, private env: Env, private fetchFn: typeof fetch = fetch) {
    const c = t.config;
    this.bucket = c.bucket; this.prefix = (c.prefix ?? "").replace(/^\/+|\/+$/g, "");
    if (t.kind === "r2") {
      this.region = "auto";
      this.base = new URL(c.endpoint || `https://${c.account_id}.r2.cloudflarestorage.com`);
      this.pathStyle = true;
    } else {
      this.region = c.region;
      this.base = new URL(c.endpoint || `https://s3.${c.region}.amazonaws.com`);
      this.pathStyle = !!c.endpoint || c.path_style === "true";
    }
  }
  private url(key: string) {
    const k = encodePath(this.prefix ? `${this.prefix}/${safeKey(key)}` : safeKey(key));
    const u = new URL(this.base.toString());
    if (this.pathStyle) u.pathname = `${u.pathname.replace(/\/$/, "")}/${this.bucket}/${k}`;
    else { u.hostname = `${this.bucket}.${u.hostname}`; u.pathname = `/${k}`; }
    return u;
  }
  private async req(method: string, u: URL, body?: Uint8Array, extra: Record<string, string> = {}) {
    const amzDate = new Date().toISOString().replace(/[-:]/g, "").replace(/\.\d{3}/, "");
    const payloadHash = body ? await sha256Hex(body) : await sha256Hex("");
    const headers: Record<string, string> = { host: u.host, "x-amz-date": amzDate, "x-amz-content-sha256": payloadHash, ...extra };
    headers.authorization = await signV4({ method, url: u, headers: { ...headers }, payloadHash, region: this.region, amzDate,
      accessKeyId: secret(this.env, this.t.secret_ref, "ACCESS_KEY_ID"), secretAccessKey: secret(this.env, this.t.secret_ref, "SECRET_ACCESS_KEY") });
    delete headers.host;
    return this.fetchFn(u, { method, headers, body: body as BodyInit | undefined });
  }
  async put(key: string, body: Uint8Array, mime: string) {
    const r = await this.req("PUT", this.url(key), body, { "content-type": mime });
    if (!r.ok) throw new StorageError(`S3: zapis nieudany (${r.status}) ${(await r.text()).slice(0, 200)}`);
    await r.body?.cancel();
  }
  async get(key: string) {
    const r = await this.req("GET", this.url(key));
    if (r.status === 404) throw new StorageError("Plik nie istnieje w magazynie", 404);
    if (!r.ok) throw new StorageError(`S3: odczyt nieudany (${r.status})`);
    return { body: new Uint8Array(await r.arrayBuffer()), mime: r.headers.get("content-type") ?? "application/octet-stream" };
  }
  async delete(key: string) {
    const r = await this.req("DELETE", this.url(key));
    if (!r.ok && r.status !== 404) throw new StorageError(`S3: usunięcie nieudane (${r.status})`);
    await r.body?.cancel();
  }
  async exists(key: string) {
    const r = await this.req("HEAD", this.url(key)); await r.body?.cancel();
    if (r.status === 404) return false;
    if (!r.ok) throw new StorageError(`S3: sprawdzenie nieudane (${r.status})`);
    return true;
  }
  anonymousUrl(key: string) { return this.url(key).toString(); }
  async health(): Promise<Health> { return {}; } // S3/R2 nie raportują wolnego miejsca (pojemność elastyczna)
}

// ---------------------------------------------------------------------------
// Azure Blob Storage (Shared Key)
// ---------------------------------------------------------------------------
export class AzureBlobAdapter implements StorageAdapter {
  private base: URL; private account: string; private container: string; private prefix: string;
  constructor(private t: Target, private env: Env, private fetchFn: typeof fetch = fetch) {
    const c = t.config;
    this.account = c.account; this.container = c.container; this.prefix = (c.prefix ?? "").replace(/^\/+|\/+$/g, "");
    // endpoint np. Azurite: http://127.0.0.1:10000/devstoreaccount1
    this.base = new URL(c.endpoint || `https://${c.account}.blob.core.windows.net`);
  }
  private url(key: string) {
    const k = encodePath(this.prefix ? `${this.prefix}/${safeKey(key)}` : safeKey(key));
    const u = new URL(this.base.toString());
    u.pathname = `${u.pathname.replace(/\/$/, "")}/${this.container}/${k}`;
    return u;
  }
  private async req(method: string, u: URL, body?: Uint8Array, extra: Record<string, string> = {}) {
    const headers: Record<string, string> = {
      "x-ms-date": new Date().toUTCString(), "x-ms-version": "2021-08-06", ...extra,
    };
    if (body) headers["content-length"] = String(body.length);
    const xms = Object.keys(headers).filter((k) => k.startsWith("x-ms-")).sort().map((k) => `${k}:${headers[k]}\n`).join("");
    // zasób kanoniczny = "/" + konto + pełna ścieżka URL (dla emulatora w stylu ścieżki zawiera ona też nazwę konta)
    const canonRes = `/${this.account}${u.pathname}`;
    const len = body && body.length > 0 ? String(body.length) : "";
    const toSign = [method, "", "", len, "", headers["content-type"] ?? "", "", "", "", "", "", "", xms + canonRes].join("\n");
    const sig = b64encode(await hmac(b64decode(secret(this.env, this.t.secret_ref, "ACCOUNT_KEY")), toSign));
    headers.authorization = `SharedKey ${this.account}:${sig}`;
    return this.fetchFn(u, { method, headers, body: body as BodyInit | undefined });
  }
  async put(key: string, body: Uint8Array, mime: string) {
    const r = await this.req("PUT", this.url(key), body, { "x-ms-blob-type": "BlockBlob", "content-type": mime });
    if (!r.ok) throw new StorageError(`Azure: zapis nieudany (${r.status}) ${(await r.text()).slice(0, 200)}`);
    await r.body?.cancel();
  }
  async get(key: string) {
    const r = await this.req("GET", this.url(key));
    if (r.status === 404) throw new StorageError("Plik nie istnieje w magazynie", 404);
    if (!r.ok) throw new StorageError(`Azure: odczyt nieudany (${r.status})`);
    return { body: new Uint8Array(await r.arrayBuffer()), mime: r.headers.get("content-type") ?? "application/octet-stream" };
  }
  async delete(key: string) {
    const r = await this.req("DELETE", this.url(key));
    if (!r.ok && r.status !== 404) throw new StorageError(`Azure: usunięcie nieudane (${r.status})`);
    await r.body?.cancel();
  }
  async exists(key: string) {
    const r = await this.req("HEAD", this.url(key)); await r.body?.cancel();
    if (r.status === 404) return false;
    if (!r.ok) throw new StorageError(`Azure: sprawdzenie nieudane (${r.status})`);
    return true;
  }
  anonymousUrl(key: string) { return this.url(key).toString(); }
  async health(): Promise<Health> { return {}; }
}

// ---------------------------------------------------------------------------
// RENGER Storage Agent – NAS / SMB i lokalny dysk serwera.
// Dane dostępowe do udziału SMB zna wyłącznie agent (montowanie w systemie serwera);
// aplikacje i ta funkcja znają tylko klucz HMAC agenta.
// ---------------------------------------------------------------------------
export async function agentSignature(key: string, method: string, path: string, date: string, bodySha: string) {
  return hex(await hmac(key, [method, path, date, bodySha].join("\n")));
}
export class AgentAdapter implements StorageAdapter {
  private base: URL;
  constructor(private t: Target, private env: Env, private fetchFn: typeof fetch = fetch) {
    this.base = new URL(t.config.agent_url);
  }
  private async req(method: string, path: string, body?: Uint8Array, extra: Record<string, string> = {}) {
    const date = String(Date.now());
    const bodySha = await sha256Hex(body ?? new Uint8Array());
    const sig = await agentSignature(secret(this.env, this.t.secret_ref, "AGENT_KEY"), method, path, date, bodySha);
    const u = new URL(this.base.toString()); u.pathname = u.pathname.replace(/\/$/, "") + path;
    return this.fetchFn(u, { method, body: body as BodyInit | undefined, headers: {
      "x-renger-date": date, "x-renger-content-sha256": bodySha, authorization: `RENGER-HMAC ${sig}`, ...extra } });
  }
  private p(key: string) { return `/v1/o/${encodePath(safeKey(key))}`; }
  async put(key: string, body: Uint8Array, mime: string) {
    const r = await this.req("PUT", this.p(key), body, { "content-type": mime });
    if (!r.ok) throw new StorageError(`Agent: zapis nieudany (${r.status}) ${(await r.text()).slice(0, 200)}`);
    await r.body?.cancel();
  }
  async get(key: string) {
    const r = await this.req("GET", this.p(key));
    if (r.status === 404) throw new StorageError("Plik nie istnieje w magazynie", 404);
    if (!r.ok) throw new StorageError(`Agent: odczyt nieudany (${r.status})`);
    return { body: new Uint8Array(await r.arrayBuffer()), mime: r.headers.get("content-type") ?? "application/octet-stream" };
  }
  async delete(key: string) {
    const r = await this.req("DELETE", this.p(key));
    if (!r.ok && r.status !== 404) throw new StorageError(`Agent: usunięcie nieudane (${r.status})`);
    await r.body?.cancel();
  }
  async exists(key: string) {
    const r = await this.req("HEAD", this.p(key)); await r.body?.cancel();
    if (r.status === 404) return false;
    if (!r.ok) throw new StorageError(`Agent: sprawdzenie nieudane (${r.status})`);
    return true;
  }
  anonymousUrl(key: string) { const u = new URL(this.base.toString()); u.pathname = u.pathname.replace(/\/$/, "") + this.p(key); return u.toString(); }
  async health(): Promise<Health> {
    const r = await this.req("GET", "/v1/health");
    if (!r.ok) throw new StorageError(`Agent niedostępny (${r.status})`);
    const j = await r.json();
    return { free_bytes: j.free_bytes ?? null, total_bytes: j.total_bytes ?? null };
  }
}

// ---------------------------------------------------------------------------
// Supabase Storage (dotychczasowe kosze sk-files / sk-backups) – klient serwisowy
// ---------------------------------------------------------------------------
// deno-lint-ignore no-explicit-any
export class SupabaseStorageAdapter implements StorageAdapter {
  // deno-lint-ignore no-explicit-any
  constructor(private t: Target, private client: any, private publicBase: string) {}
  private b() { return this.client.storage.from(this.t.config.bucket); }
  async put(key: string, body: Uint8Array, mime: string) {
    const { error } = await this.b().upload(safeKey(key), body, { contentType: mime, upsert: true });
    if (error) throw new StorageError(`Supabase Storage: ${error.message}`);
  }
  async get(key: string) {
    const { data, error } = await this.b().download(safeKey(key));
    if (error) throw new StorageError(`Supabase Storage: ${error.message}`, /not.?found/i.test(error.message) ? 404 : 502);
    return { body: new Uint8Array(await data.arrayBuffer()), mime: data.type || "application/octet-stream" };
  }
  async delete(key: string) {
    const { error } = await this.b().remove([safeKey(key)]);
    if (error) throw new StorageError(`Supabase Storage: ${error.message}`);
  }
  async exists(key: string) {
    const parts = safeKey(key).split("/"); const name = parts.pop()!;
    const { data, error } = await this.b().list(parts.join("/"), { search: name, limit: 1 });
    if (error) throw new StorageError(`Supabase Storage: ${error.message}`);
    return (data ?? []).some((f: { name: string }) => f.name === name);
  }
  anonymousUrl(key: string) { return `${this.publicBase}/storage/v1/object/public/${this.t.config.bucket}/${encodePath(safeKey(key))}`; }
  async health(): Promise<Health> { return {}; }
}

// deno-lint-ignore no-explicit-any
export function adapterFor(t: Target, env: Env, opts: { supabase?: any; supabaseUrl?: string; fetchFn?: typeof fetch } = {}): StorageAdapter {
  switch (t.kind) {
    case "s3": case "r2": return new S3Adapter(t, env, opts.fetchFn);
    case "azure_blob": return new AzureBlobAdapter(t, env, opts.fetchFn);
    case "smb_nas": case "local_server": return new AgentAdapter(t, env, opts.fetchFn);
    case "supabase_storage":
      if (!opts.supabase) throw new StorageError("Brak klienta Supabase dla magazynu Supabase Storage", 500);
      return new SupabaseStorageAdapter(t, opts.supabase, opts.supabaseUrl ?? "");
    default: throw new StorageError(`Nieobsługiwany rodzaj magazynu: ${t.kind}`, 500);
  }
}

/** Test magazynu: zapis → odczyt (porównanie SHA256) → brak publicznego dostępu → usunięcie → stan. */
export async function testTarget(a: StorageAdapter, fetchFn: typeof fetch = fetch) {
  const key = `renger-test/${crypto.randomUUID()}.txt`;
  const payload = enc.encode(`RENGER test ${new Date().toISOString()}`);
  const want = await sha256Hex(payload);
  const res: Record<string, unknown> = { write: false, read: false, integrity: false, private: null, delete: false };
  const t0 = performance.now();
  try {
    await a.put(key, payload, "text/plain"); res.write = true;
    const got = await a.get(key); res.read = true; res.integrity = (await sha256Hex(got.body)) === want;
    const anon = a.anonymousUrl(key);
    if (anon) {
      try { const r = await fetchFn(anon); await r.body?.cancel(); res.private = r.status === 400 || r.status === 401 || r.status === 403 || r.status === 404 || r.status === 409; res.anonymous_status = r.status; }
      catch { res.private = true; res.anonymous_status = "brak połączenia bez podpisu"; }
    }
    await a.delete(key); res.delete = !(await a.exists(key));
    const h = await a.health(); Object.assign(res, h);
    res.latency_ms = Math.round(performance.now() - t0);
    res.ok = res.write && res.read && res.integrity && res.delete && res.private !== false;
  } catch (e) {
    res.ok = false; res.error = (e as Error).message; res.latency_ms = Math.round(performance.now() - t0);
    try { await a.delete(key); } catch { /* sprzątanie best-effort */ }
  }
  return res;
}
