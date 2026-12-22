import { deepStrictEqual as eq } from "node:assert";
import { claims, decide, zaloga } from "./logic.ts";
const u = { id: "1", email: "Och@SK.test" }, who = { id: "1", role: "ochrona", is_active: true, full_name: "Ola" };
Deno.test("aktywne konto", () => { const d = decide(u, who, { sub: "1", aal: "aal1" }); eq([d.error, d.email, d.role, d.mfaAt], ["", "och@sk.test", "ochrona", null]); });
Deno.test("zablokowane konto blokuje też serwer", () => { const d = decide(u, { ...who, is_active: false }, { sub: "1" }); eq(d.disable && !!d.error, true); });
Deno.test("brak profilu", () => eq(decide(u, null, { sub: "1" }).disable, true));
Deno.test("token innej osoby", () => eq(!!decide(u, who, { sub: "2" }).error, true));
Deno.test("nieznana rola", () => eq(!!decide(u, { ...who, role: "szef" }, { sub: "1" }).error, true));
Deno.test("super admin bez 2FA odrzucony, z 2FA przyjęty", () => {
  const a = { ...who, role: "super_admin" };
  eq(!!decide(u, a, { sub: "1", aal: "aal1" }).error, true);
  eq(decide(u, a, { sub: "1", aal: "aal2", amr: [{ method: "password", timestamp: 50 }, { method: "totp", timestamp: 100 }] }).mfaAt, "1970-01-01T00:01:40.000Z");
});
Deno.test("odczyt tokenu z polskimi znakami", () => { const b = btoa(String.fromCharCode(...new TextEncoder().encode('{"sub":"ł"}'))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=/g, ""); eq(claims("a." + b + ".c").sub, "ł"); });
Deno.test("lista załogi: błędne wpisy i powtórzenia pominięte", () => eq(zaloga([{ email: "A@b.pl", role: "ochrona", is_active: true }, { email: "a@b.pl", role: "patrol", is_active: true }, { email: "x", role: "ochrona" }, { email: "z@b.pl", role: "szef", is_active: true }, null]).map((x) => x.email + x.role), ["a@b.plochrona"]));
