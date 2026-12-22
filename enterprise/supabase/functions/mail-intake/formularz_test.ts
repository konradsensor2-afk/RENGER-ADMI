import { deepStrictEqual as eq } from "node:assert";
import { parseForm, splitPlates, usDate } from "./formularz.ts";
// Dane zmyślone; układ jak w firmowym formularzu
const F = `Visitor Access Request Form
Owner Dept    Ewa PRZYKŁAD/Specialist/HR
Document No   TEST-Form-0001
* Subject   FIRMA TESTOWA - Wzorce
[ Visitor Information ]
1
* Visitor Name   Jan Testowy
* Affiliated Company   FIRMA TESTOWA Sp. z o.o.
* Mobile Number   +48 000 000 000
* Email Address   n/a
* Access Period   12/16/2026 ~ 12/18/2026
* IT Equipment Carrie
d In   No
List of IT Equipment
Dostawa wzorców do badania
Odbiór wzorców - 18.12.2026
* Vehicle Access   Yes
Vehicle License Plate
Number   TST 00001 / SCANIA 114
Dostawa wzorców do badania
Odbiór wzorców - 18.12.2026
* an access area   Not Applicable
Dostawa wzorców do badania
[ For Security Officer Use Only ]
Number of Visitor 1
1
* Visitor Name   Jan Testowy
Access Card No   green 031
No Bookmark
Approval   Adam Przykład , / HR/GA
12/16/2026 08:47
Comment   Visitor must be accompanied by employee.
Approval   Ewa PRZYKŁAD , / HR/GA
Comment`;
Deno.test("pełny formularz", () => {
  const r = parseForm(F)!;
  eq(r.persons, [{ name: "Jan Testowy", pass: "green 031" }]); eq(r.company, "FIRMA TESTOWA Sp. z o.o."); eq(r.plates, ["TST00001"]);
  eq([r.valid_from, r.valid_to], ["2026-12-15T23:00:00.000Z", "2026-12-18T22:59:00.000Z"]); eq(r.kind, "dostawa"); eq(r.missing, []);
  eq(r.form.vehicle, "SCANIA 114"); eq(r.form.purpose, "Dostawa wzorców do badania\nOdbiór wzorców - 18.12.2026"); eq(r.form.mobile, "+48 000 000 000"); eq(r.form.email, undefined);
  eq(r.form.doc_no, "TEST-Form-0001"); eq(r.form.subject, "FIRMA TESTOWA - Wzorce"); eq(r.form.comment, "Visitor must be accompanied by employee."); eq(r.form.access_area, "Not Applicable");
  eq(r.form.approvals, ["Adam Przykład / HR/GA", "Ewa PRZYKŁAD / HR/GA"]);
});
Deno.test("dwie osoby, sprzęt IT, bez auta", () => {
  const r = parseForm(`Visitor Access Request Form\n[Visitor Information]\nVisitor Name\nAnna Pierwsza\nAffiliated Company\nX\nAccess Period\n1/5/2027 ~ 1/5/2027\nIT Equipment Carried In\nYes\nList of IT Equipment\nLaptop Dell\nSerwis maszyny\nVehicle Access\nNo\nVehicle License Plate Number\nVisitor Name\nPiotr Drugi\nAccess Period\n1/5/2027 ~ 1/5/2027`)!;
  eq(r.persons.map((p) => p.name), ["Anna Pierwsza", "Piotr Drugi"]); eq(r.form.it_list, "Laptop Dell"); eq(r.form.purpose, "Serwis maszyny"); eq(r.kind, "serwis"); eq(r.plates, []); eq(r.missing, []);
});
Deno.test("brak tablicy przy aucie = do uzupełnienia", () => eq(parseForm("Visitor Access Request Form\nVisitor Name\nA B\nAccess Period\n1/5/2027 ~ 1/6/2027\nVehicle Access\nYes")!.missing, ["numer rejestracyjny"]));
Deno.test("zwykły e-mail to nie formularz", () => eq(parseForm("Firma: X\nKierowca: Jan"), null));
Deno.test("tablice i daty", () => { eq(splitPlates("KR 1234A, WGM12345 / MAN TGX"), { plates: ["KR1234A", "WGM12345"], vehicle: "MAN TGX" }); eq(usDate("13/40/2026"), null); });
