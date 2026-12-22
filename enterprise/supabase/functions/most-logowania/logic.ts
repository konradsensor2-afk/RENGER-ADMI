// Czyste funkcje mostu logowania (testowane w logic_test.ts)
export type Claims = { aal?: string; amr?: { method: string; timestamp: number }[]; session_id?: string; sub?: string };
export function claims(token: string): Claims {
  const p = token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
  return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(p), (c) => c.charCodeAt(0))));
}
const ROLES = ["super_admin", "komendant", "ochrona", "patrol"];
type Who = { id?: string; email?: string; full_name?: string | null; role?: string; is_active?: boolean } | null;
/** Decyzja na podstawie konta w Supabase CCTVG. disable = zablokuj też na serwerze firmowym. */
export function decide(user: { id?: string; email?: string }, who: Who, c: Claims) {
  const email = String(user?.email ?? "").toLowerCase();
  const out = { email, name: who?.full_name ?? null, role: String(who?.role ?? "brak"), mfaAt: null as string | null, error: "", disable: false };
  if (!email || !user.id || c.sub !== user.id) return { ...out, error: "Nieprawidłowe konto" };
  if (!who || who.id !== user.id || !who.is_active || !ROLES.includes(out.role)) return { ...out, error: "Konto nieaktywne lub bez roli", disable: true };
  if (c.aal === "aal2") {
    const t = (c.amr ?? []).filter((a) => a.method === "totp").map((a) => a.timestamp).sort((a, b) => b - a)[0];
    if (t) out.mfaAt = new Date(t * 1000).toISOString();
  }
  if (out.role === "super_admin" && !out.mfaAt) return { ...out, error: "Super Administrator musi potwierdzić logowanie kodem 2FA" };
  return out;
}

/** Lista kont z Supabase CCTVG: tylko poprawne wpisy, bez powtórzeń. */
export function zaloga(rows: unknown): { email: string; full_name: string | null; role: string; is_active: boolean }[] {
  const seen = new Set<string>();
  return (Array.isArray(rows) ? rows : []).map((x) => ({ email: String(x?.email ?? "").toLowerCase(), full_name: x?.full_name ? String(x.full_name).slice(0, 120) : null, role: String(x?.role ?? ""), is_active: x?.is_active === true }))
    .filter((x) => /^[^@\s]+@[^@\s]+$/.test(x.email) && ROLES.includes(x.role) && !seen.has(x.email) && !!seen.add(x.email)).slice(0, 500);
}
