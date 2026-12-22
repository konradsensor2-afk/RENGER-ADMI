// SK NEXILIS · RENGER RC 1.5 · Supabase CCTVG: PIERWSZA konfiguracja bez logowania.
// Program podaje jednorazowy klucz startowy (losowe 256 bitów, plik u właściciela). W bazie jest tylko jego skrót.
// Klucz przestaje działać po „Zakończ konfigurację” albo po terminie. Każda operacja jest sprawdzana i zapisywana w audycie w bazie.
import { createClient } from "npm:@supabase/supabase-js@2";
import { checkPassword, createAccount, setPassword } from "./konta.ts";
const cors = { "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { ...cors, "Content-Type": "application/json", "Cache-Control": "no-store" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Dozwolona tylko metoda POST" }, 405);
  let p: Record<string, unknown>;
  try { p = await req.json(); } catch { return json({ error: "Nieprawidłowe dane" }, 400); }
  const key = String(p.key ?? "").trim().toLowerCase();
  if (!/^[0-9a-f]{64}$/.test(key)) return json({ error: "Nieprawidłowy klucz startowy" }, 403);
  const h = [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(key)))].map((b) => b.toString(16).padStart(2, "0")).join("");
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false, autoRefreshToken: false } });
  const rpc = async (fn: string, args: Record<string, unknown> = {}) => {
    const { data, error } = await admin.rpc(fn, { p_hash: h, ...args });
    if (error) throw Object.assign(new Error(error.message), { status: error.code === "42501" ? 403 : 400 });
    return data;
  };
  const id = String(p.user_id ?? ""), pass = typeof p.password === "string" ? p.password : "";
  try {
    switch (p.action) {
      case "state": return json(await rpc("sk_setup_state"));
      case "add": {
        const email = String(p.email ?? "").trim().toLowerCase(), role = String(p.role ?? "");
        await rpc("sk_setup_check");
        const bad = checkPassword(pass, email, role); if (bad) return json({ error: bad }, 400);
        const a = await rpc("sk_setup_add", { p_email: email, p_role: role, p_name: p.full_name ? String(p.full_name) : null, p_apps: Array.isArray(p.apps) ? p.apps.map(String) : [] });
        return json({ ok: true, email, ...(await createAccount(admin, a, pass)) });
      }
      case "password": {
        const bad = !pass ? "Podaj hasło" : checkPassword(pass, "", ""); if (bad) return json({ error: bad }, 400);
        const email = await rpc("sk_setup_password", { p_user: id }); await setPassword(admin, id, pass); return json({ ok: true, email });
      }
      case "active": await rpc("sk_setup_active", { p_user: id, p_active: p.on === true }); return json({ ok: true });
      case "change": await rpc("sk_setup_change", { p_user: id, p_role: String(p.role ?? ""), p_apps: Array.isArray(p.apps) ? p.apps.map(String) : [] }); return json({ ok: true });
      case "server": await rpc("sk_setup_server", { p_url: String(p.url ?? ""), p_key: String(p.publishable ?? "") }); return json({ ok: true });
      case "finish": await rpc("sk_setup_finish"); return json({ ok: true });
      default: return json({ error: "Nieznana operacja" }, 400);
    }
  } catch (e) { return json({ error: (e as Error).message }, (e as { status?: number }).status ?? 502); }
});
