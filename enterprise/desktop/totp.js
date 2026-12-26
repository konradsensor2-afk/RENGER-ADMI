// Kod 2FA (TOTP, RFC 6238) dla konta superadmin w wersji testowej.
const { createHmac } = require("crypto"), A32 = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
module.exports = (sekret, licznik = Math.floor(Date.now() / 30000)) => {
  let b = 0, n = 0; const o = []; for (const c of sekret) { b = (b << 5) | A32.indexOf(c); n += 5; if (n >= 8) { o.push((b >>> (n - 8)) & 255); n -= 8; } b &= (1 << n) - 1; }
  const m = Buffer.alloc(8); m.writeBigUInt64BE(BigInt(licznik)); const h = createHmac("sha1", Buffer.from(o)).update(m).digest(), i = h[19] & 15;
  return String((h.readUInt32BE(i) & 0x7fffffff) % 1e6).padStart(6, "0");
};
