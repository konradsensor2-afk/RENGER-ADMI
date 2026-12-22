// SK NEXILIS · RENGER RC 1.4 · SERWER FIRMOWY: most logowania.
// Program loguje się w Supabase CCTVG (tylko e-mail i rola), a tu wymienia ten token na sesję serwera firmowego.
// Zmienne: RENGER_KONTA_URL i RENGER_KONTA_KEY (adres i klucz PUBLICZNY Supabase CCTVG). Tokenu nie zapisujemy.
import { createClient } from "npm:@supabase/supabase-js@2";
import { claims, decide, zaloga } from "./logic.ts";
const cors = { "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { ...cors, "Content-Type": "application/json", "Cache-Control": "no-store" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Dozwolona tylko metoda POST" }, 405);
  const base = (Deno.env.get("RENGER_KONTA_URL") ?? "").replace(/\/+$/, ""), key = Deno.env.get("RENGER_KONTA_KEY") ?? "";
  if (!base.startsWith("https://") || !key) return json({ error: "Serwer: brak ustawień RENGER_KONTA_URL / RENGER_KONTA_KEY" }, 503);
  let token = "", action = "";
  try { const b = await req.json(); token = String(b.token ?? ""); action = String(b.action ?? ""); } catch { /* niżej */ }
  if (token.split(".").length !== 3 || token.length > 8000) return json({ error: "Brak zalogowania" }, 401);
  try {
    const headers = { apikey: key, Authorization: "Bearer " + token, "Content-Type": "application/json" }, signal = AbortSignal.timeout(10000);
    // 1) Token sprawdza Supabase CCTVG (podpis, ważność, sesja) – dopiero potem ufamy jego treści
    const u = await fetch(base + "/auth/v1/user", { headers, signal });
    if (!u.ok) return json({ error: "Logowanie wygasło – zaloguj się ponownie" }, 401);
    const user = await u.json();
    const w = await fetch(base + "/rest/v1/rpc/sk_whoami", { method: "POST", headers, body: "{}", signal });
    if (!w.ok) return json({ error: "Nie można sprawdzić roli konta" }, 502);
    const c = claims(token), d = decide(user, await w.json(), c);

    // 2) To samo konto na serwerze firmowym
    const opt = { auth: { persistSession: false, autoRefreshToken: false } };
    const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, opt);
    const local = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, opt);
    const find = async () => (await admin.from("sk_profiles").select("id").eq("email", d.email).maybeSingle()).data?.id as string | undefined;
    // Załoga: Komendant lub Super Administrator pobiera listę kont, aby ludzie byli widoczni przed pierwszym logowaniem
    if (action === "zaloga") {
      if (d.error || !["super_admin", "komendant"].includes(d.role)) return json({ error: "Brak uprawnień" }, 403);
      const r = await fetch(base + "/rest/v1/rpc/sk_crew_list", { method: "POST", headers, body: "{}", signal });
      if (!r.ok) return json({ error: "Nie pobrano listy kont" }, 502);
      const { data: local } = await admin.from("sk_profiles").select("id,email,full_name,role,is_active").limit(2000);
      const have = new Map((local ?? []).map((x) => [x.email, x])); let zmiany = 0; const bledy: string[] = [];
      for (const o of zaloga(await r.json())) {
        const l = have.get(o.email), role = o.is_active ? o.role : "brak";
        if (l && l.role === role && l.is_active === o.is_active && (!o.full_name || l.full_name === o.full_name)) continue;
        try {
          let uid = l?.id as string | undefined;
          if (!uid) { if (!o.is_active) continue; const { data, error } = await admin.auth.admin.createUser({ email: o.email, email_confirm: true }); if (error) throw error; uid = data.user.id; }
          const { error } = await admin.rpc("sk_bridge_profile", { p_user: uid, p_email: o.email, p_name: o.full_name, p_role: role, p_active: o.is_active });
          if (error) throw error; zmiany++;
        } catch (e) { bledy.push(o.email); console.error("zaloga", (e as Error)?.message); }
      }
      return json({ ok: true, zmiany, bledy });
    }
    let id = await find();
    if (d.error) {
      if (id && d.disable) await admin.rpc("sk_bridge_profile", { p_user: id, p_email: d.email, p_name: null, p_role: "brak", p_active: false });
      return json({ error: d.error }, 403);
    }
    if (!id) {
      const { data, error } = await admin.auth.admin.createUser({ email: d.email, email_confirm: true });
      if (error && !(id = await find())) throw error;
      id = id ?? data.user!.id;
    }
    const { error: pe } = await admin.rpc("sk_bridge_profile", { p_user: id, p_email: d.email, p_name: d.name, p_role: d.role, p_active: true });
    if (pe) throw pe;
    const { data: link, error: le } = await admin.auth.admin.generateLink({ type: "magiclink", email: d.email });
    if (le) throw le;
    const { data: s, error: se } = await local.auth.verifyOtp({ token_hash: link.properties.hashed_token, type: "magiclink" });
    if (se || !s.session) throw se ?? new Error("brak sesji");
    const sid = claims(s.session.access_token).session_id;
    const { error: be } = await admin.rpc("sk_bridge_session", { p_session: sid, p_user: id, p_mfa_at: d.mfaAt });
    if (be) throw be;
    return json({ access_token: s.session.access_token, refresh_token: s.session.refresh_token, user_id: id, role: d.role });
  } catch (e) {
    console.error("most-logowania", (e as Error)?.message);
    return json({ error: "Serwer firmowy: nie udało się otworzyć sesji" }, 502);
  }
});
