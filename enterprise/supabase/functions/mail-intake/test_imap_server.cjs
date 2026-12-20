// Lokalny serwer IMAP do testu integracyjnego mail-intake (wiadomości fikcyjne).
// Uruchom: node test_imap_server.cjs <port>   (wymaga: npm i hoodiecrow-imap@2)
const hoodiecrow = require("hoodiecrow-imap");
const port = +process.argv[2] || 1143;
const pdf = Buffer.from("%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF").toString("base64");
const msg = (id, from, ar, body, attach) => [
  ar.map((a) => "Authentication-Results: " + a).join("\r\n"),
  `From: ${from}`, "To: ochrona@sknexilis.test", `Subject: Awizacja dostawy ${id}`, `Message-ID: <${id}@test>`,
  "Date: Sun, 20 Dec 2026 07:00:00 +0100", "MIME-Version: 1.0",
  attach ? 'Content-Type: multipart/mixed; boundary="B"' : "Content-Type: text/plain; charset=utf-8", "",
  ...(attach ? ["--B", "Content-Type: text/plain; charset=utf-8", "", body, "--B",
    'Content-Type: application/pdf; name="awizacja.pdf"', "Content-Transfer-Encoding: base64", 'Content-Disposition: attachment; filename="awizacja.pdf"', "", pdf, "--B--"] : [body])
].filter((l, i) => !(i === 0 && l === "")).join("\r\n");
const OK = "mx.sknexilis.test; spf=pass smtp.mailfrom=logistyka@sknexilis.test; dkim=pass header.d=sknexilis.test; dmarc=pass header.from=sknexilis.test";
const BODY = "Firma: Transport Testowy\nNr rej.: SK 12345\nKierowca: Jan Testowy\nPrzepustka: P-1\nData: 21.12.2026";
const server = hoodiecrow({
  plugins: ["UIDPLUS", "ENABLE", "LITERALPLUS", "IDLE", "SPECIAL-USE", "ID"],
  users: { "ochrona@sknexilis.test": { password: "haslo-testowe" } },
  storage: { "INBOX": { messages: [
    { raw: msg("m1", "Logistyka <logistyka@sknexilis.test>", [OK], BODY, true) },
    { raw: msg("m2", "logistyka@sknexilis.test", ["mx.sknexilis.test; spf=fail smtp.mailfrom=oszust.test; dkim=none; dmarc=fail header.from=sknexilis.test", OK.replace("mx.sknexilis.test", "mx.oszust.test")], BODY, false) },
    { raw: msg("m3", "obcy@example.test", ["mx.sknexilis.test; dmarc=pass header.from=example.test"], BODY, false) },
    { raw: msg("m1", "Logistyka <logistyka@sknexilis.test>", [OK], BODY, false) },
    { raw: msg("m5", "logistyka@sknexilis.test", [OK], "Proszę wpuścić jutro pracownika.", false) },
    { raw: msg("m0", "logistyka@sknexilis.test", [OK], BODY, false), flags: ["\\Seen"] }
  ] } }
});
server.listen(port, () => console.log("IMAP test na porcie " + port));
