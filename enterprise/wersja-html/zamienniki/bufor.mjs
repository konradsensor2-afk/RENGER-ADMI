// Buffer w przeglądarce + kodowanie base64url, którego pakiet „buffer” nie zna
import { Buffer } from "buffer";
if (!Buffer.b64url) { Buffer.b64url = true; const od = Buffer.from, na = Buffer.prototype.toString;
  Buffer.from = (x, k, ...r) => k === "base64url" ? od(String(x).replace(/-/g, "+").replace(/_/g, "/"), "base64") : od(x, k, ...r);
  Buffer.prototype.toString = function (k, ...r) { return k === "base64url" ? na.call(this, "base64").replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "") : na.call(this, k, ...r); }; }
globalThis.Buffer = Buffer; export { Buffer };
