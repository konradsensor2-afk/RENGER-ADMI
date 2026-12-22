// Testy jednostkowe: deno test enterprise/supabase/functions/mail-intake/logic_test.ts
import { deepStrictEqual as assertEquals } from "node:assert";
import { cleanPlate, domainsAligned, extractAddress, parseAuthResults, parseAwizacja, parseDate } from "./logic.ts";

Deno.test("adres z nagłówka From", () => {
  assertEquals(extractAddress('"Logistyka SK" <Logistyka@SKNexilis.test>'), "logistyka@sknexilis.test");
  assertEquals(extractAddress("adam@sk.test"), "adam@sk.test");
});

Deno.test("zgodność domen (subdomeny, bez zgadywania com.pl)", () => {
  assertEquals(domainsAligned("mail.firma.pl", "firma.pl"), true);
  assertEquals(domainsAligned("firma.com.pl", "oszust.com.pl"), false);
  assertEquals(domainsAligned("", "firma.pl"), false);
});

const AR_OK = "mx.sknexilis.test; spf=pass smtp.mailfrom=logistyka@sknexilis.test; dkim=pass header.d=sknexilis.test header.s=s1; dmarc=pass header.from=sknexilis.test";
Deno.test("Authentication-Results naszego serwera – pass", () => {
  const v = parseAuthResults([AR_OK], "mx.sknexilis.test", "sknexilis.test");
  assertEquals(v, { spf: "pass", dkim: "pass", dmarc: "pass", aligned: true, trusted: true });
});
Deno.test("nagłówek podrobiony przez nadawcę (inny authserv-id) – ignorowany", () => {
  const fake = AR_OK.replace("mx.sknexilis.test", "mx.oszust.test");
  const v = parseAuthResults([fake], "mx.sknexilis.test", "sknexilis.test");
  assertEquals(v.trusted, false); assertEquals(v.dmarc, "none");
});
Deno.test("brak skonfigurowanego authserv-id – brak zaufania", () => {
  assertEquals(parseAuthResults([AR_OK], "", "sknexilis.test").trusted, false);
});
Deno.test("DKIM obcej domeny nie jest zgodny", () => {
  const v = parseAuthResults(["mx.sknexilis.test; dkim=pass header.d=mailer.example; spf=fail; dmarc=fail header.from=dostawca.test"], "mx.sknexilis.test", "dostawca.test");
  assertEquals(v.aligned, false); assertEquals(v.dkim, "pass"); assertEquals(v.dmarc, "fail"); // wynik surowy, zgodność osobno → baza odrzuci
});
Deno.test("nagłówek zawinięty w kilku liniach", () => {
  const v = parseAuthResults(["mx.sknexilis.test;\r\n  dkim=pass header.d=dostawca.test;\r\n  dmarc=pass header.from=dostawca.test"], "mx.sknexilis.test", "dostawca.test");
  assertEquals(v.dmarc, "pass"); assertEquals(v.aligned, true);
});

Deno.test("tablice", () => {
  assertEquals(cleanPlate("ab 123cd"), "AB123CD");
  assertEquals(cleanPlate("RSW-1234"), "RSW1234");
  assertEquals(cleanPlate("brak"), null);
  assertEquals(cleanPlate("12345"), null);
});

Deno.test("data zimą i latem w czasie polskim", () => {
  assertEquals(parseDate("21.12.2026 07:30"), "2026-12-21T06:30:00.000Z");
  assertEquals(parseDate("2026-07-01 07:30"), "2026-07-01T05:30:00.000Z");
  assertEquals(parseDate("21.12.2026", true), "2026-12-21T22:59:00.000Z");
  assertEquals(parseDate("nie wiem"), null);
});

Deno.test("awizacja – typowy e-mail logistyki", () => {
  const p = parseAwizacja("Awizacja dostawy", [
    "Dzień dobry,", "Firma: Transport Testowy Sp. z o.o.", "Nr rej.: SK 12345, SK 9876A",
    "Kierowca: Jan Testowy; Piotr Przykład", "Przepustka: P-101, P-102", "Data: 21.12.2026", "Uwagi: rozładunek rampa 2"].join("\n"));
  assertEquals(p.kind, "dostawa");
  assertEquals(p.company, "Transport Testowy Sp. z o.o.");
  assertEquals(p.plates, ["SK12345", "SK9876A"]);
  assertEquals(p.persons, [{ name: "Jan Testowy", pass: "P-101" }, { name: "Piotr Przykład", pass: "P-102" }]);
  assertEquals(p.valid_from, "2026-12-20T23:00:00.000Z");
  assertEquals(p.valid_to, "2026-12-21T22:59:00.000Z");
  assertEquals(p.notes, "rozładunek rampa 2");
  assertEquals(p.missing, []);
});

Deno.test("awizacja – format starego programu Awizacje (tygodniowa)", () => {
  const p = parseAwizacja("Awizacja", "Imię i nazwisko: Anna Serwisant\nNumer rejestracyjny: KR 5A123\nPrzepustka osobowa: 44\nCel wizyty: serwis wózków\nData awizacji: 22.12.2026\nTermin: tygodniowa");
  assertEquals(p.kind, "serwis");
  assertEquals(p.persons, [{ name: "Anna Serwisant", pass: "44" }]);
  assertEquals(p.plates, ["KR5A123"]);
  // „Data awizacji” ustawia koniec dnia – termin tygodniowy nie nadpisuje jawnej daty końca
  assertEquals(p.valid_to, "2026-12-22T22:59:00.000Z");
});

Deno.test("awizacja – od/do i tydzień", () => {
  const p = parseAwizacja("Gość", "Osoba: Ewa Gość\nOd: 22.12.2026 08:00\nTermin: tydzień");
  assertEquals(p.valid_from, "2026-12-22T07:00:00.000Z");
  assertEquals(p.valid_to, "2026-12-29T06:59:00.000Z");
  assertEquals(p.kind, "osoba");
});

Deno.test("awizacja z brakami – do uzupełnienia", () => {
  const p = parseAwizacja("Proszę wpuścić", "Witam, proszę wpuścić jutro naszego pracownika.");
  assertEquals(p.missing, ["data", "osoby lub tablice"]);
});
Deno.test("DMARC pass dla obcej domeny nie potwierdza nadawcy", () => {
  const v = parseAuthResults(["mx.google.com; dkim=pass header.i=@zly.test; spf=pass smtp.mailfrom=x@zly.test; dmarc=pass header.from=zly.test"], "mx.google.com", "firma.test");
  assertEquals([v.dmarc, v.aligned], ["fail", false]);
});
