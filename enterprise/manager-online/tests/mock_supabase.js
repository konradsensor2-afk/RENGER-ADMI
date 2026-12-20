// Atrapa supabase-js WYŁĄCZNIE do automatycznych testów interfejsu (dane fikcyjne).
(function () {
  const S = window.__mock = Object.assign({ role: "super_admin", aal: "aal1", factor: true, calls: [] }, window.__mockInit || {});
  const users = [
    { id: "u-adam", email: "adam.test@sknexilis.test", full_name: "Adam Testowy", role: S.role, is_active: true },
    { id: "u-pat", email: "patrol1@sknexilis.test", full_name: "Jan Przykładowy", role: "patrol", is_active: true }];
  const tables = {
    sk_profiles: users,
    sk_notifications: [{ id: 1, title: "Zmiana uprawnień", body: "patrol1@sknexilis.test: patrol → ochrona", created_at: new Date().toISOString() }],
    sk_invitations: [{ id: "i1", email: "komendant@sknexilis.test", role: "komendant", status: "pending", expires_at: new Date(Date.now() + 6e8).toISOString() }],
    sk_devices: [{ id: "d1", label: "Telefon 1", platform: "android", status: "active", app_version: "3.2.0", sk_profiles: { full_name: "Jan Przykładowy" }, last_seen_at: new Date().toISOString() },
                 { id: "d2", label: "Telefon 2", platform: "android", status: "pending", sk_profiles: { full_name: "Jan Przykładowy" } }],
    sk_verified_domains: [{ domain: "sknexilis.test", created_at: new Date().toISOString() }],
    sk_approved_senders: [{ id: "s1", address: "logistyka@sknexilis.test", display_name: "Logistyka", require_auth: true, is_active: true }],
    sk_settings: [{ key: "ui.branding", scope: "operational", value: { company: "SK NEXILIS POLAND" } }],
    sk_settings_history: [], sk_audit_log: [{ at: new Date().toISOString(), actor_email: "adam.test@sknexilis.test", action: "user.role_changed", target_type: "user", details: { email: "patrol1@sknexilis.test" } }]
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
  window.supabase = { createClient() { return {
    auth: {
      getSession: async () => ({ data: { session: session() } }),
      onAuthStateChange() {},
      signInWithPassword: async ({ password }) => { if (password !== "Haslo-Testowe-123") return { error: { message: "Invalid login credentials" } }; S.loggedIn = true; return { error: null }; },
      signOut: async () => { S.loggedIn = false; return { error: null }; },
      resetPasswordForEmail: async () => ({ error: null }), updateUser: async () => ({ error: null }),
      mfa: {
        getAuthenticatorAssuranceLevel: async () => ({ data: { currentLevel: S.aal, nextLevel: S.factor ? "aal2" : "aal1" } }),
        listFactors: async () => ({ data: { all: S.factor ? [{ id: "f1", factor_type: "totp", status: "verified", friendly_name: "RENGER" }] : [], totp: S.factor ? [{ id: "f1" }] : [] } }),
        enroll: async () => ({ data: { id: "f1", totp: { qr_code: "data:image/svg+xml;base64,PHN2Zy8+", secret: "TESTSECRET" } } }),
        challenge: async () => ({ data: { id: "c1" } }),
        verify: async ({ code }) => { if (code !== "123456") return { error: { message: "invalid" } }; S.aal = "aal2"; S.factor = true; S.freshMfa = true; return { error: null }; },
        unenroll: async () => ({ error: null }) } },
    from: builder,
    rpc: async (fn, args) => { S.calls.push(["rpc", fn, args]);
      if (fn === "sk_security_status") return { data: { super_admins_active: 1, users_active: 2, users_waiting: 0, devices_active: 1, devices_pending: 1 }, error: null };
      if (fn === "sk_admin_set_role") { const u = users.find(x => x.id === args.p_user);
        if (args.p_confirm !== u.email) return { error: { message: "Potwierdzenie nie zgadza się z adresem e-mail użytkownika" } };
        if (!S.freshMfa) return { error: { message: "Operacja krytyczna: potwierdź ponownie kodem 2FA" } };
        u.role = args.p_role; return { error: null }; }
      return { data: null, error: null }; },
    functions: { invoke: async (n, o) => { S.calls.push(["fn", n, o.body]); return { data: { ok: true }, error: null }; } },
    channel() { const c = { on() { return c; }, subscribe() { return c; } }; return c; }, removeChannel() {} }; } };
})();
