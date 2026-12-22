// Skrzynki, na które przychodzą awizacje (Gmail lub inna poczta IMAP). Hasła trzyma zaszyfrowany plik sekretów, nie baza.
import { imapClient, runIntake } from "../../supabase/functions/mail-intake/intake.ts";
export const ZNANE = { "gmail.com": ["imap.gmail.com", "mx.google.com"], "googlemail.com": ["imap.gmail.com", "mx.google.com"], "outlook.com": ["outlook.office365.com", ""], "wp.pl": ["imap.wp.pl", ""], "o2.pl": ["poczta.o2.pl", ""], "onet.pl": ["imap.poczta.onet.pl", ""], "interia.pl": ["poczta.interia.pl", ""] };
export function ustawienia({ user, host, port, authserv_id }) {
  user = String(user || "").trim().toLowerCase(); if (!/^[^@\s]+@[a-z0-9.-]+\.[a-z]{2,}$/.test(user)) throw new Error("Wpisz pełny adres e-mail skrzynki");
  const z = ZNANE[user.split("@")[1]] || []; host = String(host || "").trim() || z[0] || "imap.gmail.com"; port = Number(port) || 993;
  if (!/^[a-z0-9.-]+$/i.test(host)) throw new Error("Nieprawidłowy adres serwera poczty");
  return { user, host, port, tls: true, mailbox: "INBOX", authserv_id: String(authserv_id ?? "").trim() || (host === "imap.gmail.com" ? "mx.google.com" : z[1] || "") };
}
export function blad(e, host) {
  const m = String(e?.responseText || e?.message || e);
  if (/application-specific password/i.test(m)) return "Google wymaga hasła aplikacji (16 liter), a nie zwykłego hasła do Gmaila.";
  if (e?.authenticationFailed || /auth|credentials|login/i.test(m)) return host === "imap.gmail.com" ? "Gmail odrzucił logowanie. Sprawdź adres i wklej hasło aplikacji (16 liter), nie zwykłe hasło." : "Poczta odrzuciła logowanie. Sprawdź adres i hasło.";
  if (/ENOTFOUND|EAI_AGAIN|ECONNREFUSED|ETIMEDOUT|timeout|Unexpected close/i.test(m + (e?.code || ""))) return "Brak połączenia z serwerem poczty " + host + ". Sprawdź internet.";
  return "Poczta: " + m.slice(0, 200);
}
export async function test(s, pass) {
  const c = imapClient({ ...s, pass });
  try { await c.connect(); const st = await c.status(s.mailbox, { messages: true, unseen: true }); await c.logout().catch(() => {}); return { wiadomosci: st.messages, nieprzeczytane: st.unseen }; }
  catch (e) { try { c.close(); } catch {} throw new Error(blad(e, s.host)); }
}
export async function odbierz(admin, s, pass, nadawcy) {
  if (!nadawcy.length) return { processed: 0, accepted: 0, rejected: 0, duplicates: 0, needs_review: 0, errors: [], warning: "Dodaj, od kogo przyjmować awizacje" };
  try { return await runIntake(admin, { ...s, pass, senders: nadawcy, since: new Date(Date.now() - 14 * 864e5) }); } catch (e) { throw new Error(blad(e, s.host)); }
}
/** Zaszyfrowana kopia bazy jako wiadomość w folderze „RENGER kopie” na wskazanej skrzynce. Zostaje 14 ostatnich. */
export async function wyslijKopie(s, pass, nazwa, dane) {
  if (dane.length > 17e6) throw new Error("Kopia jest za duża na pocztę (ponad 17 MB). Używaj kopii na dysku.");
  const c = imapClient({ ...s, pass }), folder = "RENGER kopie", gr = "renger" + Date.now().toString(36);
  try {
    await c.connect(); try { await c.mailboxCreate(folder); } catch { /* już jest */ }
    const tresc = [`From: RENGER <${s.user}>`, `To: ${s.user}`, `Subject: =?utf-8?B?${Buffer.from("RENGER – kopia " + nazwa).toString("base64")}?=`, `Date: ${new Date().toUTCString().replace("GMT", "+0000")}`, "MIME-Version: 1.0", `Content-Type: multipart/mixed; boundary="${gr}"`, "",
      "--" + gr, "Content-Type: text/plain; charset=utf-8", "Content-Transfer-Encoding: base64", "", Buffer.from("Zaszyfrowana kopia danych RENGER. Otworzysz ją w Konfiguracji serwera → Przywróć z kopii, hasłem do kopii.").toString("base64").replace(/.{76}/g, "$&\r\n"),
      "--" + gr, `Content-Type: application/octet-stream; name="${nazwa}"`, "Content-Transfer-Encoding: base64", `Content-Disposition: attachment; filename="${nazwa}"`, "", dane.toString("base64").replace(/.{76}/g, "$&\r\n"), `--${gr}--`, ""].join("\r\n");
    await c.append(folder, Buffer.from(tresc), ["\\Seen"]);
    const l = await c.getMailboxLock(folder); try { const u = ((await c.search({ all: true }, { uid: true })) || []).sort((a, b) => a - b); if (u.length > 14) await c.messageDelete(u.slice(0, -14).join(","), { uid: true }); } finally { l.release(); }
    await c.logout().catch(() => {});
  } catch (e) { try { c.close(); } catch {} throw new Error(blad(e, s.host)); }
}
