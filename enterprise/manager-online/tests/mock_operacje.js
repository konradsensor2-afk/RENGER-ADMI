// Atrapa supabase-js dla testów „RENGER Operacje” (dane fikcyjne, bez serwera).
(function () {
  const S = window.__mock = Object.assign({ role: "ochrona", aal: "aal1", next: "aal1", calls: [] }, window.__mockInit || {});
  const now = Date.now(), iso = t => new Date(t).toISOString();
  const T = {
    sk_profiles: [{ id: "u-me", email: "jan.ochrona@sknexilis.test", full_name: "Jan Testowy", role: S.role, is_active: true },
                  { id: "u-pat", email: "pat@sknexilis.test", full_name: "Piotr Patrol", role: "patrol", is_active: true }],
    sk_awizacje: [{ id: "a1", kind: "dostawa", company: "Firma Testowa", persons: [{ name: "Adam Kierowca", pass: "P-12" }], plates: ["AB123CD"], source: "email", needs_review: true, status: "oczekujaca", valid_from: iso(now - 36e5), valid_to: iso(now + 36e5), row_version: 1 }],
    sk_vehicles_on_site: [{ plate: "KR11111", entered_at: iso(now - 6e5), is_announced: false }],
    sk_vehicle_movements: [], sk_fire_alarms: [], sk_sos: [], sk_patrols: [], sk_incidents: [], sk_duty_book: [], sk_keys: [{ id: "k1", code: "K-01", name: "Rozdzielnia" }],
    sk_key_loans: [], sk_commands: [{ id: "c1", title: "Kontrola ogrodzenia", priority: "wysoki", recipient_role: "ochrona", status: "wyslane", row_version: 1, created_by: "u-kom" }],
    sk_command_templates: [{ id: "t1", title: "Sprawdź oświetlenie", priority: "normalny", default_due_hours: 2 }],
    sk_command_events: [], sk_procedures: [], sk_procedure_acks: [], sk_messages: [], sk_notifications: []
  };
  function builder(t) {
    let rows = T[t] || [], single = false;
    const target = { then(res, rej) { return Promise.resolve({ data: single ? rows[0] || null : rows, error: null }).then(res, rej); } };
    const p = new Proxy(target, { get(o, k) {
      if (k === "then") return o.then;
      if (["insert", "upsert", "update", "delete"].includes(k)) return (r) => { S.calls.push([k, t, r]); if (S.offlineFail && !navigator.onLine) target.then = res => Promise.resolve({ data: null, error: { message: "Failed to fetch" } }).then(res); return p; };
      if (k === "maybeSingle" || k === "single") return () => { single = true; return p; };
      return () => p; } });
    return p;
  }
  const session = () => S.loggedIn ? { user: { id: "u-me", email: T.sk_profiles[0].email } } : null;
  window.supabase = { createClient() { return {
    auth: { getSession: async () => ({ data: { session: session() } }),
      signInWithPassword: async ({ password }) => { if (password !== "Haslo-Testowe-123") return { error: { message: "Invalid login credentials" } }; S.loggedIn = true; return { error: null }; },
      signOut: async () => ({ error: null }),
      mfa: { getAuthenticatorAssuranceLevel: async () => ({ data: { currentLevel: S.aal, nextLevel: S.next } }) } },
    from: builder,
    rpc: async (fn, a) => { S.calls.push(["rpc", fn, a]);
      if (fn === "sk_check_plate") return { data: a.p_plate === "AB123CD" ? [{ awizacja_id: "a1", kind: "dostawa", company: "Firma Testowa", valid_to: iso(now + 36e5) }] : [], error: null };
      return { data: null, error: null }; },
    storage: { from: () => ({ createSignedUrl: async (p) => { S.calls.push(["signed", p]); return { data: { signedUrl: "#" }, error: null }; },
      upload: async (p) => { S.calls.push(["upload", p]); return { error: null }; } }) },
    // storage-gateway: S.noGateway = funkcja niewdrożona (404 bez odpowiedzi gateway) → zgodność wstecz
    functions: { invoke: async (n, o) => { S.calls.push(["fn", n, o.method || "POST"]);
      if (S.noGateway) return { data: null, error: { message: "not found", context: { status: 404, json: async () => ({}) } } };
      return { data: n.includes("op=get") ? new Blob(["%PDF-1.4"], { type: "application/pdf" }) : { ok: true }, error: null }; } },
    channel() { const c = { state: "joined", on() { return c; }, subscribe() { return c; } }; return c; }, removeChannel() {} }; } };
})();
