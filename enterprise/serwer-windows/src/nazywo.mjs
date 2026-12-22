// Powiadomienia na żywo (awizacje, alarmy, SOS): protokół Supabase Realtime „postgres_changes”.
import { WebSocketServer } from "ws";
export class NaZywo {
  constructor(baza, konta) {
    this.b = baza; this.k = konta; this.kl = new Set(); this.nr = 1;
    this.wss = new WebSocketServer({ noServer: true, maxPayload: 256 * 1024 });
    this.wss.on("connection", ws => this.klient(ws));
    this.bicie = setInterval(() => { for (const k of this.kl) { if (Date.now() - k.ostatnio > 90000) k.ws.terminate(); } }, 30000); this.bicie.unref?.();
  }
  async start() { this.stopNasluch = await this.b.db.listen("renger_zmiana", t => { this.kolejka = (this.kolejka || Promise.resolve()).then(() => this.zmiana(JSON.parse(t))).catch(e => console.error("na żywo", e.message)); }); }
  polacz(req, sock, head) { this.wss.handleUpgrade(req, sock, head, ws => this.wss.emit("connection", ws, req)); }
  klient(ws) {
    const k = { ws, kanaly: new Map(), ostatnio: Date.now() }; this.kl.add(k);
    ws.on("close", () => this.kl.delete(k)); ws.on("error", () => {});
    ws.on("message", d => this.wiadomosc(k, d).catch(e => console.error("na żywo", e.message)));
  }
  wyslij(k, topic, event, payload, ref = null) { if (k.ws.readyState === 1) k.ws.send(JSON.stringify({ topic, event, payload, ref })); }
  async wiadomosc(k, d) {
    k.ostatnio = Date.now(); let m; try { m = JSON.parse(d.toString()); } catch { return; }
    if (Array.isArray(m)) m = { join_ref: m[0], ref: m[1], topic: m[2], event: m[3], payload: m[4] };
    const ok = (r = {}) => this.wyslij(k, m.topic, "phx_reply", { status: "ok", response: r }, m.ref);
    if (m.topic === "phoenix" && m.event === "heartbeat") return ok();
    if (m.event === "phx_join") {
      if (k.kanaly.size >= 50) return; const claims = await this.k.kto(m.payload?.access_token);   // bez logowania kanał jest pusty, token może dojść chwilę później
      const pc = (m.payload?.config?.postgres_changes || []).slice(0, 30).map(x => ({ id: this.nr++, event: x.event, schema: x.schema, table: x.table, ...(x.filter ? { filter: x.filter } : {}) }));
      k.kanaly.set(m.topic, { claims, pc }); ok({ postgres_changes: pc });
      return this.wyslij(k, m.topic, "system", { channel: m.topic.replace(/^realtime:/, ""), extension: "postgres_changes", message: "Subscribed to PostgreSQL", status: "ok" });
    }
    if (m.event === "phx_leave") { k.kanaly.delete(m.topic); ok(); return this.wyslij(k, m.topic, "phx_close", {}, m.ref); }
    if (m.event === "access_token") { const c = k.kanaly.get(m.topic), n = await this.k.kto(m.payload?.access_token); if (c) c.claims = n; }
  }
  async zmiana({ t, o, id }) {
    if (!this.b.nazywo.has(t)) return; const cache = new Map(), kiedy = new Date().toISOString();
    const kol = [...(this.b.tabele.get(t) || [])].map(([name, type]) => ({ name, type }));
    for (const k of this.kl) for (const [topic, c] of k.kanaly) {
      if (!c.claims) continue;
      const pas = c.pc.filter(x => x.table === t && (x.event === "*" || x.event === o)); if (!pas.length) continue;
      const kto = c.claims.sub + "|" + c.claims.session_id;
      if (!cache.has(kto)) cache.set(kto, await (async () => {
        const akt = (await this.b.q("select 1 from auth.sessions where id=$1", [c.claims.session_id])).length; if (!akt) return false; if (o === "DELETE") return {};
        return this.b.jako(c.claims, async tx => (await tx.query(`select to_jsonb(x) j from public."${t}" x where x.id::text = $1`, [id])).rows[0]?.j || null); })());
      const w = cache.get(kto); if (w === false) { k.kanaly.delete(topic); this.wyslij(k, topic, "phx_close", {}); continue; } if (!w) continue;
      const ids = pas.filter(x => { if (!x.filter || o === "DELETE") return true; const f = x.filter.match(/^(\w+)=eq\.(.*)$/); return f ? String(w[f[1]]) === f[2] : false; }).map(x => x.id); if (!ids.length) continue;
      this.wyslij(k, topic, "postgres_changes", { ids, data: { schema: "public", table: t, type: o, commit_timestamp: kiedy, columns: kol, errors: null, ...(o === "DELETE" ? { old_record: { id } } : { record: w, ...(o === "UPDATE" ? { old_record: { id } } : {}) }) } });
    }
  }
  async stop() { clearInterval(this.bicie); await this.stopNasluch?.(); for (const k of this.kl) k.ws.terminate(); this.wss.close(); }
}
