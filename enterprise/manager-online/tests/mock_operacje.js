// Atrapa supabase-js dla testów „RENGER Operacje” (dane fikcyjne, bez serwera).
(function () {
  const S = window.__mock = Object.assign({ role: "ochrona", aal: "aal1", next: "aal1", calls: [] }, window.__mockInit || {});
  const now = Date.now(), iso = t => new Date(t).toISOString();
  const T = {
    sk_profiles: [{ id: "u-me", email: "jan.ochrona@sknexilis.test", full_name: "Jan Testowy", role: S.role, is_active: true },
                  { id: "u-pat", email: "pat@sknexilis.test", full_name: "Piotr Patrol", role: "patrol", is_active: true }],
    sk_awizacje: [{ id: "a1", kind: "dostawa", company: "Firma Testowa", persons: [{ name: "Adam Kierowca", pass: "P-12" }], plates: ["AB123CD"], form: { doc_no: "TEST-1", mobile: "+48 000", purpose: "Dostawa <b>testowa</b>", vehicle: "SCANIA", comment: "Tylko z opiekunem", it_equipment: "No" }, source: "email", needs_review: true, status: "oczekujaca", valid_from: iso(now - 36e5), valid_to: iso(now + 36e5), row_version: 1 }],
    sk_vehicles_on_site: [{ plate: "KR11111", entered_at: iso(now - 6e5), is_announced: false }],
    sk_cargo_checks: [{ id: "g1", plate: "TST0001", status: "zamknieta", entry_at: iso(now - 72e5), exit_at: iso(now), entry_photo: "u/a.jpg", exit_photo: "u/b.jpg", verdict: "podejrzane", exit_note: "przykryta plandeka", analysis: { ok: true, zones: [{ x: .4, y: .5, w: .2, h: .25 }] }, ai: { opis: "Brakuje <beczki>.", brakuje: ["czerwona beczka"] } }],
    sk_vehicle_movements: [], sk_fire_alarms: [], sk_sos: [], sk_patrols: [], sk_incidents: [], sk_duty_book: [], sk_keys: [{ id: "k1", code: "K-01", name: "Rozdzielnia" }],
    sk_key_loans: [], sk_commands: [{ id: "c1", title: "Kontrola ogrodzenia", priority: "wysoki", recipient_role: "ochrona", status: "wyslane", row_version: 1, created_by: "u-kom" }],
    sk_command_templates: [{ id: "t1", title: "Sprawdź oświetlenie", priority: "normalny", default_due_hours: 2 }],
    sk_command_events: [], sk_procedures: [], sk_procedure_acks: [], sk_messages: [], sk_notifications: []
  };
  const os = (id, name, post, x = {}) => ({ id, name, email: id + "@sk.test", role: "ochrona", duty: post ? { since: iso(now - 72e5), post_id: post } : null, seen: post ? iso(now - 6e4) : iso(now - 9e6), patrols: post ? 3 : 0, incidents: 0, sos: false, ...x });
  const CREW = admin => { const A = os("o1", "Ola Pierwsza", "p1"), B = os("o2", "Bartek <Drugi>", null), C = os("o3", "Celina Trzecia", "p3", { role: "patrol", incidents: 1 }), D = os("o4", "Darek Czwarty", null, { seen: null });
    return { admin, at: iso(now), sites: [{ id: "s1", name: "Zakład A", address: "ul. Przykładowa 1", note: null, commanders: [{ id: "k1", name: "Kazimierz Komendant" }], posts: [{ id: "p1", name: "Brama główna", crew: [A, B] }, { id: "p2", name: "Brama towarowa", crew: [B] }] },
        { id: "s2", name: "Magazyn B", address: null, note: null, commanders: [], posts: [{ id: "p3", name: "Portiernia", crew: [C] }] }],
      free: [D], staff: [A, B, C, D].map(x => ({ id: x.id, name: x.name, role: x.role })), commanders: admin ? [{ id: "k1", name: "Kazimierz Komendant" }, { id: "k2", name: "Krystyna Komendant" }] : [] }; };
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
      setSession: async () => ({ error: null }), signInWithOtp: async a => { S.calls.push(["otp-send", a.email, a.options]); return { error: null }; },
      verifyOtp: async ({ email, token, type }) => { S.calls.push(["otp", email, type]); if (token !== "123456") return { error: { message: "Token has expired or is invalid" } }; S.loggedIn = true; return { error: null }; },
      signInWithPassword: async ({ password }) => { if (password !== "Haslo-Testowe-123") return { error: { message: "Invalid login credentials" } }; S.loggedIn = true; return { error: null }; },
      signOut: async () => ({ error: null }),
      mfa: { getAuthenticatorAssuranceLevel: async () => ({ data: { currentLevel: S.aal, nextLevel: S.next } }) } },
    from: builder,
    rpc: async (fn, a) => { S.calls.push(["rpc", fn, a]);
      if (fn === "sk_whoami") return { data: { id: "k-me", email: T.sk_profiles[0].email, full_name: T.sk_profiles[0].full_name, role: S.role, is_active: !S.blocked, apps: S.apps }, error: null };
      if (fn === "sk_my_posts") return { data: [{ post_id: "p1", post: "Brama główna", site: "Zakład A" }], error: null };
      if (fn === "sk_crew_view") return { data: S.crew || CREW(S.role === "super_admin"), error: null };
      if (fn === "sk_server_info") return { data: S.noServer ? null : { url: "https://serwer.test", publishable: "anon" }, error: null };
      if (fn === "sk_check_plate") return { data: a.p_plate === "AB123CD" ? [{ awizacja_id: "a1", kind: "dostawa", company: "Firma Testowa", valid_to: iso(now + 36e5) }] : [], error: null };
      return { data: null, error: null }; },
    storage: { from: () => ({ createSignedUrl: async (p) => { S.calls.push(["signed", p]); return { data: { signedUrl: "#" }, error: null }; },
      upload: async (p) => { S.calls.push(["upload", p]); return { error: null }; } }) },
    // storage-gateway: S.noGateway = funkcja niewdrożona (404 bez odpowiedzi gateway) → zgodność wstecz
    functions: { invoke: async (n, o) => { S.calls.push(["fn", n, o.method || "POST"]);
      if (n === "most-logowania") return S.bridgeDenied ? { data: null, error: { message: "x", context: { status: 403, json: async () => ({ error: "Konto nieaktywne lub bez roli" }) } } } : { data: { access_token: "a", refresh_token: "b", user_id: "u-me" }, error: null };
      if (S.noGateway) return { data: null, error: { message: "not found", context: { status: 404, json: async () => ({}) } } };
      return { data: n.includes("op=get") ? new Blob(["%PDF-1.4"], { type: "application/pdf" }) : { ok: true }, error: null }; } },
    channel() { const c = { state: "joined", on() { return c; }, subscribe() { return c; } }; return c; }, removeChannel() {} }; } };
})();
