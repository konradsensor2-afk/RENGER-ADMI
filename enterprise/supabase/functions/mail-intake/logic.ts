// SK NEXILIS · RENGER · logika odbioru awizacji e-mail (czyste funkcje, testowane w logic_test.ts)

export type AuthVerdict = { spf: string; dkim: string; dmarc: string; aligned: boolean; trusted: boolean };

/** Adres e-mail z nagłówka From ("Jan <jan@x.pl>" → "jan@x.pl"). */
export function extractAddress(from: string): string {
  const m = String(from || "").match(/<([^>]+)>/);
  return (m ? m[1] : String(from || "")).trim().toLowerCase();
}

/** Domena z zależnością subdomen: mail.firma.pl ↔ firma.pl (bez zgadywania sufiksów publicznych). */
export function domainsAligned(a: string, b: string): boolean {
  a = (a || "").toLowerCase().replace(/^@/, "").replace(/\.$/, "");
  b = (b || "").toLowerCase().replace(/^@/, "").replace(/\.$/, "");
  if (!a || !b) return false;
  return a === b || a.endsWith("." + b) || b.endsWith("." + a);
}

/**
 * Analiza nagłówków Authentication-Results. Ufamy WYŁĄCZNIE nagłówkom dopisanym przez nasz serwer
 * odbiorczy (authserv-id z konfiguracji) – nagłówek dopisany przez nadawcę jest ignorowany.
 */
export function parseAuthResults(headers: string[], authservId: string, fromDomain: string): AuthVerdict {
  const out: AuthVerdict = { spf: "none", dkim: "none", dmarc: "none", aligned: false, trusted: false };
  const want = (authservId || "").trim().toLowerCase();
  if (!want) return out;
  const header = headers.map((h) => h.replace(/\r?\n\s+/g, " ").trim())
    .find((h) => h.split(";")[0].trim().split(/\s+/)[0].toLowerCase() === want);
  if (!header) return out;
  out.trusted = true;
  for (const part of header.split(";").slice(1)) {
    const m = part.trim().match(/^(spf|dkim|dmarc)\s*=\s*([a-z]+)(.*)$/i);
    if (!m) continue;
    const method = m[1].toLowerCase(), result = m[2].toLowerCase(), props = m[3];
    const prop = (name: string) => (props.match(new RegExp(name.replace(".", "\\.") + "\\s*=\\s*\"?([^\\s;\"]+)", "i")) || [])[1] || "";
    if (method === "dmarc") {
      const hf = prop("header.from");
      if (result === "pass" && (!hf || domainsAligned(hf, fromDomain))) out.dmarc = "pass";
      else if (out.dmarc !== "pass") out.dmarc = result === "pass" ? "fail" : result;   // „pass” dla innej domeny niż w polu Od to nie jest potwierdzenie
    } else if (method === "dkim") {
      const d = prop("header.d") || prop("header.i").split("@").pop() || "";
      if (result === "pass" && domainsAligned(d, fromDomain)) { out.dkim = "pass"; out.aligned = true; }
      else if (out.dkim !== "pass") out.dkim = result;
    } else if (method === "spf") {
      const mf = (prop("smtp.mailfrom").split("@").pop() || "");
      if (result === "pass") { out.spf = "pass"; if (domainsAligned(mf, fromDomain)) out.aligned = true; }
      else if (out.spf !== "pass") out.spf = result;
    }
  }
  return out;
}

// ---------------- parser treści awizacji ----------------
export type ParsedAwizacja = {
  kind: string; company: string | null; persons: { name: string; pass?: string }[]; plates: string[];
  valid_from: string | null; valid_to: string | null; notes: string | null; missing: string[];
};

const strip = (s: string) => s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/ł/g, "l").replace(/Ł/g, "L").toLowerCase();
const KIND_WORDS: [RegExp, string][] = [
  [/dostaw|rozladun|zaladun|transport/, "dostawa"], [/serwis|usluga|naprawa|przeglad/, "serwis"],
  [/prac[ay]|remont|budow|montaz/, "praca"], [/pojazd|samochod|auto\b|ciezarow/, "pojazd"],
  [/firma/, "firma"], [/gosc|osob|wizyt|spotkan/, "osoba"],
];
export function guessKind(text: string): string | null {
  const t = strip(text);
  for (const [re, k] of KIND_WORDS) if (re.test(t)) return k;
  return null;
}

/** Tablica: 4–8 znaków, litery i cyfry, co najmniej jedna cyfra i jedna litera. */
export function cleanPlate(p: string): string | null {
  const v = String(p || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
  return v.length >= 4 && v.length <= 8 && /\d/.test(v) && /[A-Z]/.test(v) ? v : null;
}

/** Czas lokalny Europe/Warsaw → ISO z właściwym przesunięciem (zima/lato). */
export function warsawISO(y: number, mo: number, d: number, h = 0, mi = 0): string | null {
  if (!(mo >= 1 && mo <= 12 && d >= 1 && d <= 31 && h >= 0 && h <= 23 && mi >= 0 && mi <= 59)) return null;
  const guess = Date.UTC(y, mo - 1, d, h, mi);
  const fmt = new Intl.DateTimeFormat("en-GB", { timeZone: "Europe/Warsaw", hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit" });
  const offsetAt = (t: number) => {
    const p = Object.fromEntries(fmt.formatToParts(new Date(t)).map((x) => [x.type, x.value]));
    return Date.UTC(+p.year, +p.month - 1, +p.day, +p.hour, +p.minute) - t;
  };
  let t = guess - offsetAt(guess); t = guess - offsetAt(t);
  const dt = new Date(t);
  return isNaN(dt.getTime()) ? null : dt.toISOString();
}

/** "21.12.2026", "21.12.2026 7:30", "2026-12-21 07:30", "21.12" (bieżący rok) */
export function parseDate(s: string, endOfDay = false, now = new Date()): string | null {
  const t = String(s || "").trim();
  let m = t.match(/(\d{1,2})[.\-/](\d{1,2})(?:[.\-/](\d{2,4}))?(?:\D+(\d{1,2})[:.](\d{2}))?/);
  let y: number, mo: number, d: number, h: number | undefined, mi: number | undefined;
  const iso = t.match(/(\d{4})-(\d{1,2})-(\d{1,2})(?:[T\s]+(\d{1,2}):(\d{2}))?/);
  if (iso) { y = +iso[1]; mo = +iso[2]; d = +iso[3]; h = iso[4] ? +iso[4] : undefined; mi = iso[5] ? +iso[5] : undefined; }
  else if (m) { d = +m[1]; mo = +m[2]; y = m[3] ? (+m[3] < 100 ? 2000 + +m[3] : +m[3]) : now.getFullYear(); h = m[4] ? +m[4] : undefined; mi = m[5] ? +m[5] : undefined; }
  else return null;
  if (h === undefined) { h = endOfDay ? 23 : 0; mi = endOfDay ? 59 : 0; }
  return warsawISO(y, mo, d, h, mi ?? 0);
}

const LABELS: [string, RegExp][] = [
  ["company", /^(firma|przewoznik|dostawca|kontrahent|nazwa firmy)$/],
  ["plates", /^(nr\.? ?rej(estracyjny|\.)?|numer rejestracyjny|nr rejestracyjny pojazdu|tablic[ae]( rejestracyjn[ae])?|rejestracja|pojazd|nr pojazdu)$/],
  ["persons", /^(imie i nazwisko|imiona i nazwiska|kierowca|kierowcy|osoba|osoby|gosc|goscie|pracownik|pracownicy)$/],
  ["pass", /^(przepustka|przepustka osobowa|nr przepustki|numer przepustki|przepustki)$/],
  ["date", /^(data|data awizacji|data wjazdu|dzien|termin wizyty)$/],
  ["from", /^(od|wazna od|data od|od dnia|poczatek)$/],
  ["to", /^(do|wazna do|data do|do dnia|koniec)$/],
  ["kind", /^(rodzaj|typ|cel|cel wizyty|rodzaj przepustki|przepustka na)$/],
  ["term", /^(termin|okres|czas)$/],
  ["notes", /^(uwagi|opis|informacje)$/],
];

export function parseAwizacja(subject: string, text: string, now = new Date()): ParsedAwizacja {
  const r: ParsedAwizacja = { kind: "osoba", company: null, persons: [], plates: [], valid_from: null, valid_to: null, notes: null, missing: [] };
  const passes: string[] = []; let kind: string | null = null, term = "";
  for (const raw of String(text || "").split(/\r?\n/)) {
    const line = raw.replace(/^[\s>*•\-–]+/, "").trim();
    const m = line.match(/^([^:]{2,40}?)\s*[:]\s*(.+)$/);
    if (!m) continue;
    const label = strip(m[1]).replace(/\s+/g, " ").trim(), value = m[2].trim();
    const key = LABELS.find(([, re]) => re.test(label))?.[0];
    if (!key) continue;
    const list = value.split(/\s*[,;/]\s*|\s+i\s+/).map((x) => x.trim()).filter(Boolean);
    if (key === "company" && !r.company) r.company = value.slice(0, 200);
    else if (key === "plates") for (const p of list) { const c = cleanPlate(p); if (c && !r.plates.includes(c)) r.plates.push(c); }
    else if (key === "persons") for (const p of list) { if (/[a-ząćęłńóśźż]{2,}/i.test(p)) r.persons.push({ name: p.slice(0, 120) }); }
    else if (key === "pass") passes.push(...list);
    else if (key === "date") { r.valid_from = parseDate(value, false, now); r.valid_to = parseDate(value, true, now); }
    else if (key === "from") r.valid_from = parseDate(value, false, now);
    else if (key === "to") r.valid_to = parseDate(value, true, now);
    else if (key === "kind") kind = guessKind(value) ?? kind;
    else if (key === "term") term = strip(value);
    else if (key === "notes") r.notes = value.slice(0, 2000);
  }
  passes.forEach((p, i) => { if (r.persons[i]) r.persons[i].pass = p.slice(0, 40); });
  r.kind = kind ?? guessKind(subject) ?? (r.plates.length && !r.persons.length ? "pojazd" : "osoba");
  if (r.valid_from && !r.valid_to) {
    const f = new Date(r.valid_from);
    const days = /tydzien|tygodni/.test(term) ? 7 : 1;
    const end = new Date(f.getTime() + days * 864e5 - 6e4);
    r.valid_to = end.toISOString();
  }
  if (/dlugoterm/.test(term) && !r.valid_to) r.missing.push("data końca (przepustka długoterminowa)");
  if (!r.valid_from) r.missing.push("data");
  if (!r.persons.length && !r.plates.length) r.missing.push("osoby lub tablice");
  return r;
}
