import { deepStrictEqual as eq } from "node:assert";
import { checkPassword } from "./konta.ts";
Deno.test("hasło wymagane dla Super Administratora i Komendanta", () => { eq(!!checkPassword("", "a@b.pl", "super_admin"), true); eq(!!checkPassword(undefined, "a@b.pl", "komendant"), true); });
Deno.test("ochrona i patrol mogą być bez hasła (kod)", () => { eq(checkPassword("", "a@b.pl", "ochrona"), ""); eq(checkPassword("", "a@b.pl", "patrol"), ""); });
Deno.test("zasady haseł", () => { eq(!!checkPassword("krotkie1", "a@b.pl", "ochrona"), true); eq(!!checkPassword("samelitery", "a@b.pl", "ochrona"), true); eq(!!checkPassword("kowalski2026", "kowalski@b.pl", "ochrona"), true); eq(checkPassword("Żółta-brama-42", "a@b.pl", "super_admin"), ""); });
