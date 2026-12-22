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
