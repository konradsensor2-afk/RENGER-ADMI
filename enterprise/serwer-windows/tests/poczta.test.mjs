// Skrzynka na awizacje i kopia na poczcie: próba na lokalnym serwerze IMAP (hoodiecrow).
import { after, before, test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs"; import os from "node:os"; import path from "node:path"; import { createRequire } from "node:module";
const req = createRequire(import.meta.url), { Silnik, Kopie } = req("../dist/silnik.cjs"), hoodie = req("hoodiecrow-imap"), { ImapFlow } = req("imapflow"), { simpleParser } = req("mailparser");
const dir = fs.mkdtempSync(path.join(os.tmpdir(), "renger-p-")), szyfr = { zamknij: t => Buffer.from(t).toString("base64"), otworz: t => Buffer.from(t, "base64").toString() }; let s, srv, port;
const list = (od, temat, tresc, ar = "") => `${ar}From: ${od}\r\nTo: ochrona@gmail.com\r\nSubject: ${temat}\r\nMessage-ID: <${Math.random()}@t>\r\nDate: ${new Date().toUTCString()}\r\nMIME-Version: 1.0\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n${tresc}`;
const AR = d => `Authentication-Results: mx.google.com;\r\n dkim=pass header.i=@${d};\r\n spf=pass smtp.mailfrom=x@${d};\r\n dmarc=pass header.from=${d}\r\n`;
const forma = "Visitor Access Request Form\n[ Visitor Information ]\nVisitor Name\nJan Przykładowy\nAffiliated Company\nFirma Testowa\nMobile Number\n500000000\nEmail Address\nn/a\nAccess Period\n12/22/2026 ~ 12/23/2026\nIT Equipment Carried In\nNo\nVehicle Access\nYes\nVehicle License Plate Number\nKR 1234A / SCANIA\naccess area\nMagazyn\n";
before(async () => {
  srv = hoodie({ plugins: ["UIDPLUS", "ENABLE", "LITERALPLUS", "IDLE", "SPECIAL-USE", "ID"], users: { "ochrona@gmail.com": { password: "abcdabcdabcdabcd" } }, storage: { INBOX: { messages: [
    { raw: list("Logistyka <logistyka@firma.test>", "Awizacja", forma, AR("firma.test")) }, { raw: list("Bank <info@bank.test>", "Prywatne", "Twój wyciąg", AR("bank.test")) }, { raw: list("Logistyka <logistyka@firma.test>", "Podrobiona", forma, AR("zly.test")) }] }, "": { separator: "/", folders: {} } } });
  await new Promise(r => srv.listen(0, r)); port = srv.server ? srv.server.address().port : srv.address().port;
  s = new Silnik({ dir, zasoby: path.join(import.meta.dirname, "../dist"), szyfr, porty: { lokalny: 0, siec: 0, udp: 0 } }); s.wczytaj = req; await s.start();
  s.ust.skrzynki = [{ user: "ochrona@gmail.com", host: "127.0.0.1", port, tls: false, mailbox: "INBOX", authserv_id: "mx.google.com" }]; s.sek.poczta["ochrona@gmail.com"] = "abcdabcdabcdabcd";
});
after(async () => { await s.stop({ kopia: false }); srv.close?.(); fs.rmSync(dir, { recursive: true, force: true }); setTimeout(() => process.exit(process.exitCode || 0), 200); });
const klient = async () => { const c = new ImapFlow({ host: "127.0.0.1", port, secure: false, logger: false, auth: { user: "ochrona@gmail.com", pass: "abcdabcdabcdabcd" } }); await c.connect(); return c; };
test("bez listy nadawców nic nie jest czytane", async () => { const w = await s.odbierzPoczte(); assert.equal(w.processed, 0); assert.match(w.warning, /od kogo/); });
test("awizacja od zatwierdzonego nadawcy trafia do ochrony, podrobiona nie, prywatna zostaje nietknięta", async () => {
  await s.baza.q("insert into public.sk_approved_senders(address) values ('logistyka@firma.test')"); const w = await s.odbierzPoczte(); assert.deepEqual(w.errors, []); assert.equal(w.accepted, 1); assert.equal(w.rejected, 1);
  const a = (await s.baza.q("select company, plates, persons, form from public.sk_awizacje"))[0]; assert.equal(a.company, "Firma Testowa"); assert.deepEqual(a.plates, ["KR1234A"]); assert.equal(a.persons[0].name, "Jan Przykładowy"); assert.equal(a.form.access_area, "Magazyn");
  const c = await klient(), l = await c.getMailboxLock("INBOX"); const nie = await c.search({ seen: false }, { uid: true }); assert.equal(nie.length, 1); assert.match((await c.fetchOne(String(nie[0]), { envelope: true }, { uid: true })).envelope.subject, /Prywatne/); l.release(); await c.logout(); assert.equal((await s.odbierzPoczte()).processed, 0);
});
test("błędne hasło daje zrozumiały komunikat", async () => { const stare = s.sek.poczta["ochrona@gmail.com"]; s.sek.poczta["ochrona@gmail.com"] = "zle"; const w = await s.odbierzPoczte(); assert.match(w.errors[0], /odrzuciła logowanie/); s.sek.poczta["ochrona@gmail.com"] = stare; });
test("zaszyfrowana kopia na poczcie da się odczytać tylko hasłem", async () => {
  s.ust.kopie = { poczta: "ochrona@gmail.com" }; s.sek.kopia = "Haslo-do-kopii"; await s.kopia(true); const c = await klient(), l = await c.getMailboxLock("RENGER kopie"); const u = await c.search({ all: true }, { uid: true }); assert.equal(u.length, 1);
  const m = await simpleParser((await c.fetchOne(String(u[0]), { source: true }, { uid: true })).source); l.release(); await c.logout(); const z = m.attachments[0].content; assert.ok(Kopie.zaszyfrowana(z)); assert.throws(() => Kopie.odszyfruj(z, "zle-haslo-xx")); assert.equal(Kopie.odszyfruj(z, "Haslo-do-kopii")[0], 0x1f);
});
