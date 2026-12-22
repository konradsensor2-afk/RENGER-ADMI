// Z którym serwerem łączy się ten komputer: serwer na tym komputerze, serwer firmowy w sieci albo konto CCTVG (Supabase).
const fs = require("fs"), path = require("path"), tls = require("tls"), http = require("http"), dgram = require("dgram"), os = require("os");
const { spawn } = require("child_process"), { createHash } = require("crypto");
const A = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const kodSerwera = odc => { let n = BigInt("0x" + Buffer.from(odc, "base64").subarray(0, 8).toString("hex")), s = ""; for (let i = 0; i < 12; i++) { s += A[Number(n & 31n)]; n >>= 5n; } return s.match(/.{4}/g).join("-"); };
module.exports = (wspolny, porty = { udp: 47815, siec: 47816, lokalny: 47817 }) => {
  const PORT_UDP = porty.udp, PORT_SIEC = porty.siec;
  const plik = path.join(wspolny, "polaczenie.json"), plikSerwer = path.join(wspolny, "serwer.json"), plikDziala = path.join(wspolny, "serwer-dziala.json");
  const czytaj = f => { try { return JSON.parse(fs.readFileSync(f, "utf8")); } catch { return null; } };
  const pisz = (f, d) => { fs.mkdirSync(wspolny, { recursive: true }); fs.writeFileSync(f + ".tmp", JSON.stringify(d, null, 2), { mode: 0o600 }); fs.renameSync(f + ".tmp", f); };
  const pytaj = (port, ms = 1500) => new Promise(ok => { const r = http.get({ host: "127.0.0.1", port, path: "/renger/info", timeout: ms }, x => { let t = ""; x.on("data", d => t += d).on("end", () => { try { ok(JSON.parse(t).renger ? JSON.parse(t) : null); } catch { ok(null); } }); }); r.on("error", () => ok(null)).on("timeout", () => { r.destroy(); ok(null); }); });
  /** Uruchamia serwer w tle (ikona przy zegarze) i czeka, aż odpowie. */
  async function uruchomSerwer(exe, argumenty, ms = 90000) {
    let d = czytaj(plikDziala); if (d && await pytaj(d.port)) return d;
    fs.rmSync(plikDziala, { force: true });
    const env = { ...process.env }; delete env.ELECTRON_RUN_AS_NODE; const p = spawn(exe, argumenty, { detached: true, stdio: "ignore", env }); p.unref(); const koniec = Date.now() + ms;
    while (Date.now() < koniec) { await new Promise(r => setTimeout(r, 300)); d = czytaj(plikDziala); if (d?.blad) throw new Error(d.blad); if (d?.port && await pytaj(d.port)) return d; }
    throw new Error("Serwer na tym komputerze nie uruchomił się w ciągu " + ms / 1000 + " s");
  }
  function cel(adres) { const m = String(adres || "").trim().toLowerCase().replace(/^https?:\/\//, "").replace(/\/.*$/, "").match(/^([a-z0-9.-]+)(?::(\d{2,5}))?$/); if (!m) throw new Error("Wpisz adres serwera, np. 192.168.1.20"); return { host: m[1], port: Number(m[2]) || PORT_SIEC }; }
  /** Odczytuje certyfikat serwera i jego nazwę. Certyfikatu nie uznajemy, dopóki osoba nie porówna kodu. */
  function sprawdz(adres) {
    const { host, port } = cel(adres);
    return new Promise((ok, zle) => { const s = tls.connect({ host, port, rejectUnauthorized: false, servername: /^[\d.]+$/.test(host) ? undefined : host, timeout: 6000 }, () => { const c = s.getPeerCertificate(true), odcisk = createHash("sha256").update(c.raw).digest("base64"); let t = ""; s.setEncoding("utf8"); s.on("data", d => t += d).on("end", () => { try { const i = JSON.parse(t.slice(t.indexOf("\r\n\r\n") + 4).replace(/^[0-9a-f]+\r\n|\r\n0\r\n\r\n$/gi, "")); if (!i.renger) throw 0; ok({ host, port, odcisk, kod: kodSerwera(odcisk), nazwa: String(i.nazwa).slice(0, 60), klucz: String(i.klucz), wersja: i.wersja }); } catch { zle(new Error("Pod tym adresem nie ma serwera RENGER")); } });
        s.write(`GET /renger/info HTTP/1.1\r\nHost: ${host}\r\nConnection: close\r\n\r\n`); });
      s.on("timeout", () => { s.destroy(); zle(new Error("Serwer nie odpowiada. Sprawdź adres, sieć i zaporę Windows na serwerze.")); }); s.on("error", e => zle(new Error(e.code === "ECONNREFUSED" ? "Pod tym adresem serwer RENGER nie działa." : "Nie można połączyć się z serwerem. Sprawdź adres i sieć."))); });
  }
  /** Szuka serwerów w sieci firmy (rozgłoszenie UDP). Znaleziony adres i tak wymaga porównania kodu. */
  function szukaj(ms = 2500) {
    return new Promise(ok => { const s = dgram.createSocket("udp4"), w = new Map(); s.on("error", () => { try { s.close(); } catch {} ok([]); });
      s.on("message", (m, r) => { try { const d = JSON.parse(m); if (d.renger === 1 && Number.isInteger(d.port)) w.set(r.address, { adres: r.address + (d.port === PORT_SIEC ? "" : ":" + d.port), nazwa: String(d.nazwa).slice(0, 60) }); } catch {} });
      s.bind(() => { s.setBroadcast(true); const cele = new Set(["255.255.255.255"]); for (const l of Object.values(os.networkInterfaces())) for (const x of l || []) if ((x.family === "IPv4" || x.family === 4) && !x.internal) cele.add(x.address.split(".").map((b, i) => (+b | (~+x.netmask.split(".")[i] & 255))).join("."));
        const pyt = () => { for (const c of cele) s.send("RENGER?1", PORT_UDP, c, () => {}); }; pyt(); setTimeout(pyt, 700); });
      setTimeout(() => { try { s.close(); } catch {} ok([...w.values()]); }, ms); });
  }
  return { porty, plik, plikSerwer, plikDziala, czytaj, pisz, pytaj, uruchomSerwer, sprawdz, szukaj, kodSerwera };
};
