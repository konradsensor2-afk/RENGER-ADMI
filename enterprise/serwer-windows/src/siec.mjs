// Sieć firmowa: certyfikat serwera, kod do porównania i wyszukiwanie serwera (UDP).
import { createHash, generateKeyPairSync, randomBytes } from "node:crypto";
import dgram from "node:dgram";
import os from "node:os";
import forge from "node-forge";
export const PORT_UDP = 47815, PORT_SIEC = 47816, PORT_LOKALNY = 47817;
export function certyfikat() {
  const { privateKey, publicKey } = generateKeyPairSync("rsa", { modulusLength: 2048, publicKeyEncoding: { type: "spki", format: "pem" }, privateKeyEncoding: { type: "pkcs1", format: "pem" } });
  const c = forge.pki.createCertificate(); c.publicKey = forge.pki.publicKeyFromPem(publicKey); c.serialNumber = "00" + randomBytes(12).toString("hex");
  c.validity.notBefore = new Date(Date.now() - 864e5); c.validity.notAfter = new Date(Date.now() + 20 * 365 * 864e5);
  const n = [{ name: "commonName", value: "RENGER Serwer" }, { name: "organizationName", value: "RENGER" }]; c.setSubject(n); c.setIssuer(n);
  c.setExtensions([{ name: "basicConstraints", cA: false }, { name: "keyUsage", digitalSignature: true, keyEncipherment: true }, { name: "extKeyUsage", serverAuth: true }, { name: "subjectAltName", altNames: [{ type: 2, value: "renger-serwer" }] }]);
  c.sign(forge.pki.privateKeyFromPem(privateKey), forge.md.sha256.create()); return { klucz: privateKey, cert: forge.pki.certificateToPem(c) };
}
export const odcisk = pem => createHash("sha256").update(Buffer.from(pem.replace(/-----[^-]+-----|\s/g, ""), "base64")).digest("base64");
const A = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
/** Kod serwera do porównania na ekranie: 12 znaków (60 bitów) z odcisku certyfikatu. */
export function kodSerwera(odc) { const b = Buffer.from(odc, "base64"); let n = BigInt("0x" + b.subarray(0, 8).toString("hex")), s = ""; for (let i = 0; i < 12; i++) { s += A[Number(n & 31n)]; n >>= 5n; } return s.match(/.{4}/g).join("-"); }
export function adresy() {
  return Object.entries(os.networkInterfaces()).flatMap(([n, l]) => (l || []).filter(x => (x.family === "IPv4" || x.family === 4) && !x.internal && !x.address.startsWith("169.254.")).map(x => ({ ip: x.address, w: /virtual|vmware|vethernet|docker|wsl|hyper-v|loopback|tailscale|vpn/i.test(n) ? 1 : 0 }))).sort((a, b) => a.w - b.w).map(x => x.ip);
}
export function oglaszaj(dane, port = PORT_UDP) {
  const s = dgram.createSocket({ type: "udp4", reuseAddr: true });
  s.on("message", (m, r) => { if (m.toString().startsWith("RENGER?1")) s.send(JSON.stringify({ renger: 1, ...dane() }), r.port, r.address, () => {}); }); s.on("error", () => { try { s.close(); } catch {} });
  s.bind(port); return () => { try { s.close(); } catch {} };
}
