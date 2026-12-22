// Atrapa supabase-js WYŁĄCZNIE do automatycznych testów interfejsu (dane fikcyjne).
(function () {
  const S = window.__mock = Object.assign({ role: "super_admin", aal: "aal1", factor: true, calls: [] }, window.__mockInit || {});
  const nas = { id: "t-nas", name: "NAS Zakład", kind: "smb_nas", config: { agent_url: "https://nas-agent.sknexilis.test:8787", share: "\\\\NAS01\\RENGER" }, secret_ref: "NAS", enabled: true, is_default: false, objects: 1204, bytes: 8.2e8,
    health: { online: true, checked_at: new Date().toISOString(), latency_ms: 9, free_bytes: 6e10, total_bytes: 1e12 } };
  S.infra = { profile: { mode: S.infraMode || "hybrid", api_url: S.noUrl ? null : "https://renger.sknexilis.test", https_mode: "internal_ca", tls_min: "1.2", cert_expires_at: new Date(Date.now() + 20 * 864e5).toISOString(), vendor_telemetry: false, auth_mode: "supabase_auth" },
    db: { version: "17.6", size_bytes: 52428800, connections: 14, max_connections: 100, schema: ["0001_core_auth_rbac","0006_infrastruktura_magazyny"] },
    targets: [{ id: "t-sb", name: "Supabase Storage (sk-files)", kind: "supabase_storage", config: { bucket: "sk-files" }, enabled: true, is_default: true, objects: 10, bytes: 3e6, health: null },
              nas, { id: "t-r2", name: "R2 Zdjęcia", kind: "r2", config: { bucket: "renger-foto", account_id: "0123456789abcdef0123456789abcdef" }, secret_ref: "R2_FOTO", enabled: true, objects: 0, bytes: 0, health: { online: false, checked_at: new Date().toISOString(), last_error: "Timeout" } }],
    routes: [{ category: "incident_photos", label: "Zdjęcia incydentów", kind: "files", target_id: "t-nas", retention_days: 365 },
             { category: "anpr_photos", label: "Zdjęcia tablic rejestracyjnych (ANPR)", kind: "files", target_id: "t-sb", retention_days: 30 },
             { category: "awizacje", label: "Awizacje", kind: "records", target_id: null, retention_days: null }],
    migrations: [{ id: "m1", category: "incident_photos", from_target: "t-sb", to_target: "t-nas", status: "done", total: 1204, verified: 1204, failed: 0 }],
    backup_schedule: { enabled: true, frequency: "daily", at_hour: 2, keep_last: 14, last_run_at: new Date().toISOString(), last_status: "ok" }, errors_24h: 1 };
  const users = [
    { id: "u-adam", email: "adam.test@sknexilis.test", full_name: "Adam Testowy", role: S.role, is_active: true },
    { id: "u-pat", email: "patrol1@sknexilis.test", full_name: "Jan Przykładowy", role: "patrol", is_active: true, managed: true, apps: [] }];
  const tables = {
    sk_profiles: users,
    sk_notifications: [{ id: 1, title: "Zmiana uprawnień", body: "patrol1@sknexilis.test: patrol → ochrona", created_at: new Date().toISOString() }],
    sk_invitations: [{ id: "i1", email: "komendant@sknexilis.test", role: "komendant", status: "pending", expires_at: new Date(Date.now() + 6e8).toISOString() }],
    sk_devices: [{ id: "d1", label: "Telefon 1", platform: "android", status: "active", app_version: "3.2.0", sk_profiles: { full_name: "Jan Przykładowy" }, last_seen_at: new Date().toISOString() },
                 { id: "d2", label: "Telefon 2", platform: "android", status: "pending", sk_profiles: { full_name: "Jan Przykładowy" } }],
    sk_verified_domains: [{ domain: "sknexilis.test", created_at: new Date().toISOString() }],
    sk_approved_senders: [{ id: "s1", address: "logistyka@sknexilis.test", display_name: "Logistyka", require_auth: true, is_active: true }],
    sk_settings: [{ key: "ui.branding", scope: "operational", value: { company: "SK NEXILIS POLAND" } }],
    sk_settings_history: [],
    sk_event_categories: [{ id: "c1", module: "incydent", name: "Usterka", color: "#f2b233", sort_order: 2, is_active: true }],
    sk_form_definitions: [], sk_command_templates: [], sk_report_templates: [], sk_route_points: [], sk_patrol_schedules: [], sk_keys: [],
    sk_checkpoints: [{ id: "cp1", tag_uid: "TAG-A", name: "Brama główna", is_active: true }],
    sk_routes: [{ id: "r1", name: "Obchód nocny", max_duration_min: 60, is_active: true }],
    sk_email_inbox: [{ received_at: new Date().toISOString(), sender: "logistyka@sknexilis.test", subject: "Awizacja dostawy", spf: "pass", dkim: "pass", dmarc: "pass", auth_aligned: true, accepted: true },
                     { received_at: new Date().toISOString(), sender: "oszust@example.test", subject: "Pilne", spf: "fail", dkim: "none", dmarc: "fail", auth_aligned: false, accepted: false, reject_reason: "Nadawca spoza listy zatwierdzonych" }],
    sk_server_events: [{ id: 1, at: new Date().toISOString(), level: "error", source: "storage", message: "R2 Zdjęcia: Timeout" },
                       { id: 2, at: new Date().toISOString(), level: "warning", source: "storage", message: "Mniej niż 10% wolnego miejsca w magazynie" }],
    sk_backups: [{ id: "b0", kind: "dane", created_at: new Date().toISOString(), size_bytes: 61000, sha256: "c".repeat(64), storage_path: "harmonogram/2026-12/renger_kopia_x.json.gz", via_gateway: true },
                 { id: "b1", kind: "dane", created_at: new Date().toISOString(), size_bytes: 52000, sha256: "a".repeat(64), storage_path: "2026-12/k.json.gz" }], sk_audit_log: [{ at: new Date().toISOString(), actor_email: "adam.test@sknexilis.test", action: "user.role_changed", target_type: "user", details: { email: "patrol1@sknexilis.test" } }]
  };
  function builder(t) {
    let rows = tables[t] || [], filt = null, single = false;
    const b = { select() { return b; }, order() { return b; }, limit() { return b; }, is() { return b; },
      eq(c, v) { filt = [c, v]; return b; }, insert(r) { S.calls.push(["insert", t, r]); return b; },
      update(r) { S.calls.push(["update", t, r]); return b; }, delete() { S.calls.push(["delete", t]); return b; },
      maybeSingle() { single = true; return b; },
      then(res) { let d = filt ? rows.filter(r => r[filt[0]] === filt[1]) : rows; return Promise.resolve({ data: single ? d[0] || null : d, error: null }).then(res); } };
    return b;
  }
  const session = () => S.loggedIn ? { user: { id: "u-adam", email: users[0].email } } : null;
  window.supabase = { createClient(u, k, opts) {
    // trwała sesja przez podany magazyn (jak supabase-js: options.auth.storage) – do testu hasła aplikacji
    const st = opts?.auth?.storage, sk = opts?.auth?.storageKey || "sb-auth";
    const persist = async () => { if (st) { if (S.loggedIn) await st.setItem(sk, JSON.stringify({ user: "u-adam", aal: S.aal })); else await st.removeItem(sk); } };
    return {
    auth: {
      getSession: async () => { if (st && !S.loggedIn) { const v = await st.getItem(sk); if (v) { const o = JSON.parse(v); S.loggedIn = true; S.aal = o.aal; } } return { data: { session: session() } }; },
      onAuthStateChange() {}, setSession: async () => ({ error: null }),
      signInWithPassword: async ({ password }) => { if (password !== "Haslo-Testowe-123") return { error: { message: "Invalid login credentials" } }; S.loggedIn = true; await persist(); return { error: null }; },
      signOut: async () => { S.loggedIn = false; await persist(); return { error: null }; },
      resetPasswordForEmail: async (email, opts) => { S.calls.push(["reset", email, opts || null]); return { error: null }; },
      verifyOtp: async ({ email, token, type }) => { S.calls.push(["otp", email, type]); if (token !== "654321") return { error: { message: "Token has expired or is invalid" } }; S.loggedIn = true; return { error: null }; }, updateUser: async (u) => { S.calls.push(["updateUser", !!u.password]); return { error: null }; },
      mfa: {
        getAuthenticatorAssuranceLevel: async () => ({ data: { currentLevel: S.aal, nextLevel: S.factor ? "aal2" : "aal1" } }),
        listFactors: async () => ({ data: { all: S.factor ? [{ id: "f1", factor_type: "totp", status: "verified", friendly_name: "RENGER" }] : [], totp: S.factor ? [{ id: "f1" }] : [] } }),
        enroll: async () => ({ data: { id: "f1", totp: { qr_code: "data:image/svg+xml;base64,PHN2Zy8+", secret: "TESTSECRET" } } }),
        challenge: async () => ({ data: { id: "c1" } }),
        verify: async ({ code }) => { if (code !== "123456") return { error: { message: "invalid" } }; S.aal = "aal2"; S.factor = true; S.freshMfa = true; await persist(); return { error: null }; },
        unenroll: async () => ({ error: null }) } },
    from: builder,
    rpc: async (fn, args) => { S.calls.push(["rpc", fn, args]);
      if (fn === "sk_server_info") return { data: S.noServer ? null : { url: "https://serwer.test", publishable: "anon" }, error: null };
      if (fn === "sk_admin_set_setting" && args.p_key === "server.dane") { S.noServer = false; return { data: null, error: null }; }
      if (fn === "sk_security_status") return { data: { super_admins_active: 1, users_active: 2, users_waiting: 0, devices_active: 1, devices_pending: 1 }, error: null };
      if (fn === "sk_admin_set_role") { const u = users.find(x => x.id === args.p_user);
        if (args.p_confirm !== u.email) return { error: { message: "Potwierdzenie nie zgadza się z adresem e-mail użytkownika" } };
        if (!S.freshMfa) return { error: { message: "Operacja krytyczna: potwierdź ponownie kodem 2FA" } };
        u.role = args.p_role; return { error: null }; }
      if (fn === "sk_admin_diagnostics") return { data: { schema: ["0001","0002","0003"], db_size_mb: 12.4, server_time: new Date().toISOString(),
        devices: [{ label: "Telefon 1", status: "active", app_version: "3.2.0", last_seen_at: new Date().toISOString() }], devices_silent_24h: 0,
        open_fire_alarms: 0, open_sos: 0, overdue_commands: 1, awizacje_to_review: 0, emails_rejected_24h: 2, last_backup: new Date().toISOString(), unfinished_patrols: 0 }, error: null };
      if (fn === "sk_admin_infra_status") return { data: S.infra, error: null };
      if (["sk_admin_set_infra","sk_admin_upsert_storage_target","sk_admin_set_route","sk_admin_set_default_target","sk_admin_delete_storage_target","sk_admin_import_infra"].includes(fn)) {
        if (!S.freshMfa) return { error: { message: "Operacja krytyczna: potwierdź ponownie kodem 2FA" } };
        if (fn === "sk_admin_set_infra") { if (args.p.api_url && !/^https:/.test(args.p.api_url)) return { error: { message: "violates check constraint sk_infra_profile_api_url_check" } }; Object.assign(S.infra.profile, args.p); }
        if (fn === "sk_admin_upsert_storage_target") { S.infra.targets.push({ id: "t-new", name: args.p.name, kind: args.p.kind, config: args.p.config, secret_ref: args.p.secret_ref, enabled: true, objects: 0, bytes: 0 }); return { data: "t-new", error: null }; }
        if (fn === "sk_admin_set_route") { const r = S.infra.routes.find(x => x.category === args.p_category); if (args.p_migrate) { S.infra.migrations.unshift({ id: "m-new", category: args.p_category, from_target: r.target_id, to_target: args.p_target, status: "planned", total: 3, verified: 0, failed: 0 }); return { data: "m-new", error: null }; } r.target_id = args.p_target; r.retention_days = args.p_retention_days; return { data: null, error: null }; }
        if (fn === "sk_admin_delete_storage_target") { const t = S.infra.targets.find(x => x.id === args.p_id); if (args.p_confirm !== t.name) return { error: { message: "Przepisz dokładnie nazwę magazynu, aby potwierdzić" } }; S.infra.targets = S.infra.targets.filter(x => x.id !== args.p_id); }
        if (fn === "sk_admin_import_infra") return { data: { targets: args.p.targets.length, routes: args.p.routes.length, missing_secrets: ["NAS"] }, error: null };
        return { data: null, error: null }; }
      if (fn === "sk_admin_export_infra") return { data: { format: "renger-infra/1", targets: S.infra.targets.map(t => ({ name: t.name, kind: t.kind, config: t.config, secret_ref: t.secret_ref })), routes: [], profile: S.infra.profile }, error: null };
      if (fn === "sk_admin_config_snapshot") return { data: { format: "renger-config-1", created_at: new Date().toISOString(), sk_settings: [] }, error: null };
      return { data: null, error: null }; },
    storage: { from: () => ({ createSignedUrl: async (p, ttl) => { S.calls.push(["signed", p, ttl]); return { data: { signedUrl: "https://test.supabase.co/storage/v1/object/sign/sk-files/" + p + "?token=abc" }, error: null }; },
      list: async () => ({ data: [{ name: "RENGER_ANDROID_2026-12-20-08-00.apk", created_at: new Date().toISOString(), metadata: { size: 41943040 } }], error: null }),
      upload: async (p) => { S.calls.push(["upload", p]); return { error: null }; } }) },
    functions: { invoke: async (n, o) => { S.calls.push(["fn", n, o.body]);
      if (n === "most-logowania") return { data: { access_token: "a", refresh_token: "b", user_id: "srv-adam" }, error: null };
      const zle = (m, status = 403) => ({ data: null, error: { message: "x", context: { status, json: async () => ({ error: m }) } } });
      if (n === "admin-konta") return { data: o.body.action === "add" ? { ok: true, email: o.body.email, user_id: "u-new" } : { ok: true, email: "jan.guard@gmail.com", code: "24681357" }, error: null };
      if (n === "start-konfiguracji") { const b = o.body, L = S.start = S.start || { ppl: [{ id: "u-w", email: "wlasciciel@cctvg.test", full_name: "Właściciel", role: "super_admin", is_active: true, managed: false, apps: [] }], server: null };
        if (b.key !== "a".repeat(64) || L.done) return zle("Klucz startowy jest nieprawidłowy, wygasł albo konfiguracja jest już zakończona");
        if (b.action === "state") return { data: { people: L.ppl, server: L.server }, error: null };
        if (b.action === "add") { if (L.ppl.some(x => x.email === b.email)) return zle("Konto " + b.email + " już istnieje", 400); L.ppl.push({ id: "n" + L.ppl.length, email: b.email, full_name: b.full_name, role: b.role, apps: b.apps, is_active: true, managed: true }); return { data: { ok: true, email: b.email, user_id: "n", existed: false }, error: null }; }
        if (b.action === "change") Object.assign(L.ppl.find(x => x.id === b.user_id), { role: b.role, apps: b.apps });
        if (b.action === "active") L.ppl.find(x => x.id === b.user_id).is_active = b.on;
        if (b.action === "server") L.server = { url: b.url, publishable: b.publishable };
        if (b.action === "finish") { if (!L.ppl.some(x => x.role === "super_admin" && x.managed)) return zle("Najpierw dodaj co najmniej jednego Super Administratora z hasłem", 400); L.done = true; }
        return { data: { ok: true }, error: null }; }
      if (n === "mail-intake" && o.body.action === "test") return { data: { ok: true, mailbox: "INBOX", messages: 12, unseen: 2, warning: null }, error: null };
      if (n === "mail-intake" && o.body.action === "run") return { data: { ok: true, processed: 2, accepted: 1, needs_review: 0, rejected: 1, duplicates: 0, errors: [] }, error: null };
      if (n.startsWith("storage-gateway?op=test")) { const t = S.infra.targets.find(x => x.id === o.body.target_id);
        if (t.kind === "r2") return { data: { ok: false, write: false, read: false, integrity: false, delete: false, private: null, latency_ms: 5000, error: "S3: zapis nieudany (403) SignatureDoesNotMatch" }, error: null };
        t.health = { online: true, checked_at: new Date().toISOString(), latency_ms: 14, free_bytes: 7e11, total_bytes: 1e12 };
        return { data: { ok: true, write: true, read: true, integrity: true, private: true, delete: true, latency_ms: 14, free_bytes: 7e11, total_bytes: 1e12 }, error: null }; }
      if (n.startsWith("storage-gateway?op=get")) return { data: new Blob(["kopia"]), error: null };
      if (n === "admin-backup" && o.body.action === "backup") return { data: { ok: true, size_bytes: 53000, sha256: "b".repeat(64) }, error: null };
      return { data: { ok: true }, error: null }; } },
    channel() { const c = { state: "joined", on() { return c; }, subscribe() { return c; } }; return c; }, removeChannel() {} }; } };
})();
