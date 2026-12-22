// SK NEXILIS · RENGER RC 1.4 · odczyt firmowego formularza „Visitor Access Request Form” (treść e-maila lub PDF).
// Układ: etykieta → wartość; tekst wizyty stoi bez etykiety po polach IT / pojazd / strefa.
import { type ParsedAwizacja, warsawISO } from "./logic.ts";

export type FormFields = { doc_no?: string; subject?: string; mobile?: string; email?: string; it_equipment?: string; it_list?: string;
  purpose?: string; vehicle_access?: string; vehicle?: string; access_area?: string; comment?: string; approvals?: string[] };
export type ParsedForm = ParsedAwizacja & { form: FormFields };

const L: [string, string][] = [["sec_visitor", "\\[\\s*Visitor Information\\s*\\]"], ["sec_guard", "\\[\\s*For Security Officer Use Only\\s*\\]"],
  ["doc", "Document\\s*No\\.?"], ["subject", "Subject"], ["security", "Security\\s*/\\s*Valid\\w*"], ["shared", "Shared\\s*with"], ["owner", "Owner\\s*Dept\\.?"],
  ["name", "Visitor\\s*Name"], ["company", "Affiliated\\s*Company"], ["mobile", "Mobile\\s*Number"], ["email", "Email\\s*Address"], ["period", "Access\\s*Period"],
  ["it", "IT\\s*Equipment\\s*Carrie\\s*d\\s*In"], ["itlist", "List\\s*of\\s*IT\\s*Equipment"], ["veh", "Vehicle\\s*Access"], ["plate", "Vehicle\\s*License\\s*Plate\\s*Number"],
  ["area", "(?:an\\s*)?access\\s*area"], ["card", "Access\\s*Card\\s*No\\.?"], ["count", "Number\\s*of\\s*Visitor\\s*\\d*"], ["bookmark", "No\\s*Bookmark"], ["approval", "Approval"], ["comment", "Comment"]];
const RE = new RegExp("(?:\\*\\s*)?(?:" + L.map(([k, s]) => `(?<${k}>${s})`).join("|") + ")\\s*:?", "gi");
const clean = (s: string) => s.replace(/[ \t\u00a0]+/g, " ").replace(/ *\n */g, "\n").trim();
const lines = (s: string) => clean(s).split("\n").map((x) => x.trim()).filter(Boolean);
const na = (s: string) => /^(n\/?a|not applicable|brak|-)?$/i.test(s.trim());

export function isForm(text: string) { return /Visitor\s*Access\s*Request\s*Form/i.test(text) || (/Visitor\s*Name/i.test(text) && /Access\s*Period/i.test(text)); }

/** 12/16/2026 (miesiąc/dzień/rok – format systemu firmowego); 2026-12-16 też działa. */
export function usDate(s: string, end = false): string | null {
  const a = s.match(/(\d{1,2})\/(\d{1,2})\/(\d{4})/), b = s.match(/(\d{4})[-.](\d{1,2})[-.](\d{1,2})/);
  const [y, m, d] = a ? [+a[3], +a[1], +a[2]] : b ? [+b[1], +b[2], +b[3]] : [0, 0, 0];
  return y ? warsawISO(y, m, d, end ? 23 : 0, end ? 59 : 0) : null;
}
/** „TST 0001 / SCANIA 114, KR 1234A” → tablice + opis pojazdu */
export function splitPlates(s: string) {
  const plates: string[] = [], rest: string[] = [];
  for (const part of s.split(/\s*[\/,;]\s*/).filter(Boolean)) {
    const v = part.toUpperCase().replace(/[^A-Z0-9]/g, "");
    if (/^[A-Z]{1,3}[ -]?[0-9][0-9A-Z ]{2,5}$/i.test(part.trim()) && v.length >= 5 && v.length <= 8 || /^[A-Z]{2,3}[0-9A-Z]{4,5}$/.test(v) && /\d/.test(v) && !/\s/.test(part.trim())) { if (!plates.includes(v)) plates.push(v); }
    else rest.push(part.trim());
  }
  return { plates, vehicle: rest.join(" / ") };
}

export function parseForm(raw: string): ParsedForm | null {
  if (!isForm(raw)) return null;
  const text = String(raw).replace(/\r/g, ""), hits: { k: string; s: number; e: number }[] = [];
  for (const m of text.matchAll(RE)) { const k = Object.entries(m.groups!).find(([, v]) => v)![0]; hits.push({ k, s: m.index!, e: m.index! + m[0].length }); }
  const seg = hits.map((h, i) => ({ k: h.k, v: clean(text.slice(h.e, hits[i + 1]?.s ?? text.length)) }));
  const guard = seg.findIndex((x) => x.k === "sec_guard"), main = guard < 0 ? seg : seg.slice(0, guard), tail = guard < 0 ? [] : seg.slice(guard);
  const from = main.findIndex((x) => x.k === "sec_visitor"), body = from < 0 ? main : main.slice(from), head = from < 0 ? main : main.slice(0, from);
  const one = (a: typeof seg, k: string) => lines(a.find((x) => x.k === k)?.v ?? "")[0] ?? "";
  const r: ParsedForm = { kind: "osoba", company: null, persons: [], plates: [], valid_from: null, valid_to: null, notes: null, missing: [], form: {} };
  const purpose = new Set<string>(), vehicles: string[] = [];
  for (const { k, v } of body) {
    const ls = lines(v), first = ls[0] ?? "";
    if (k === "name" && first && !na(first)) r.persons.push({ name: first.slice(0, 120) });
    else if (k === "company" && first) r.company ??= first.slice(0, 200);
    else if (k === "mobile" && !na(first)) r.form.mobile ??= first.slice(0, 40);
    else if (k === "email" && !na(first)) r.form.email ??= first.slice(0, 120);
    else if (k === "period" && !r.valid_from) { const [a, b] = v.split(/~|–|—/); r.valid_from = usDate(a ?? ""); r.valid_to = usDate(b ?? a ?? "", true); }
    else if (k === "it") { r.form.it_equipment ??= first; ls.slice(1).forEach((x) => purpose.add(x)); }
    else if (k === "itlist") { const yes = /^(yes|tak)/i.test(r.form.it_equipment ?? ""); if (yes && first) r.form.it_list ??= first.slice(0, 300); ls.slice(yes ? 1 : 0).forEach((x) => purpose.add(x)); }
    else if (k === "veh") { r.form.vehicle_access ??= first; ls.slice(1).forEach((x) => purpose.add(x)); }
    else if (k === "plate") {
      const s = splitPlates(first);
      if (s.plates.length) { r.plates.push(...s.plates.filter((p) => !r.plates.includes(p))); if (s.vehicle) vehicles.push(s.vehicle); ls.slice(1).forEach((x) => purpose.add(x)); }
      else ls.forEach((x) => { if (!na(x)) purpose.add(x); });
    } else if (k === "area") { r.form.access_area ??= first; ls.slice(1).forEach((x) => purpose.add(x)); }
  }
  const p = [...purpose].join("\n").slice(0, 1500); if (p) r.form.purpose = p;
  if (vehicles.length) r.form.vehicle = [...new Set(vehicles)].join(", ").slice(0, 200);
  r.form.doc_no = one(head, "doc").slice(0, 80) || undefined; r.form.subject = one(head, "subject").slice(0, 300) || undefined;
  // część ochrony: karta dostępu przypisana do osoby
  let who = "";
  for (const { k, v } of tail) {
    const first = lines(v)[0] ?? "";
    if (k === "name") who = first;
    else if (k === "card" && first) { const x = r.persons.find((q) => q.name === who && !q.pass); if (x) x.pass = first.slice(0, 40); }
    else if (k === "approval" && first) (r.form.approvals ??= []).length < 6 && r.form.approvals!.push(first.replace(/\s*,\s*\/\s*/, " / ").slice(0, 120));
    else if (k === "comment" && first && !/^\d{1,2}\/\d{1,2}\/\d{4}/.test(first)) r.form.comment ??= first.slice(0, 500);
  }
  const t = (p + " " + (r.form.subject ?? "")).toLowerCase();
  r.kind = /dostaw|odbi[oó]r|rozładun|załadun|delivery/.test(t) ? "dostawa" : /serwis|napraw|przegląd|service/.test(t) ? "serwis" : /prace|monta|remont/.test(t) ? "praca" : "osoba";
  if (!r.valid_from) r.missing.push("okres wizyty");
  if (!r.persons.length) r.missing.push("imię i nazwisko");
  if (/^(yes|tak)/i.test(r.form.vehicle_access ?? "") && !r.plates.length) r.missing.push("numer rejestracyjny");
  return r;
}
