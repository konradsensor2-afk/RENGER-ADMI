// Wspólne dla admin-konta i start-konfiguracji: zakładanie konta z hasłem i zasady haseł.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

export const MIN_PASS = 10;
/** Komunikat błędu albo pusty tekst. Hasło jest wymagane dla Super Administratora i Komendanta. */
export function checkPassword(pass: unknown, email: string, role: string): string {
  const p = typeof pass === "string" ? pass : "";
  if (!p) return ["super_admin", "komendant"].includes(role) ? "Podaj hasło – dla tej roli jest wymagane" : "";
  if (p.length < MIN_PASS || p.length > 72 || !/\d/.test(p) || !/\p{L}/u.test(p)) return `Hasło: co najmniej ${MIN_PASS} znaków, litery i cyfry`;
  const user = email.split("@")[0].toLowerCase();
  if (user.length >= 4 && p.toLowerCase().includes(user)) return "Hasło nie może zawierać adresu e-mail";
  return "";
}
type Added = { email: string; user_id: string | null; invitation_id: string | null };
/** Zakłada konto po wpisie z bazy. Zwraca id i informację, czy konto istniało wcześniej (wtedy hasła nie ruszamy). */
export async function createAccount(admin: SupabaseClient, a: Added, password: string) {
  if (a.user_id) return { user_id: a.user_id, existed: true };
  const { data, error } = await admin.auth.admin.createUser({ email: a.email, email_confirm: true, ...(password ? { password } : {}) });
  if (error) {
    await admin.from("sk_invitations").update({ status: "revoked" }).eq("id", a.invitation_id);
    throw new Error("Nie założono konta: " + error.message);
  }
  const { error: e2 } = await admin.rpc("sk_account_mark_managed", { p_user: data.user.id });
  if (e2) throw new Error(e2.message);
  return { user_id: data.user.id, existed: false };
}
export async function setPassword(admin: SupabaseClient, user: string, password: string) {
  const { error } = await admin.auth.admin.updateUserById(user, { password });
  if (error) throw new Error("Nie zmieniono hasła: " + error.message);
}
