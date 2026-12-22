// Baza: PostgreSQL wbudowany w program (PGlite). Te same migracje i reguły RLS co na dużym serwerze.
import { createHash } from "node:crypto";
import fs from "node:fs";
import path from "node:path";

const sha = t => createHash("sha256").update(t).digest("hex");
export class Baza {
  constructor(db, dir) { this.db = db; this.dir = dir; }

  static async otworz({ dir, schemat, migracje, kopia = null }) {
    const { PGlite } = await import("@electric-sql/pglite");
    const { pgcrypto } = await import("@electric-sql/pglite/contrib/pgcrypto");
    fs.mkdirSync(path.dirname(dir), { recursive: true });
    const db = await PGlite.create(dir, { extensions: { pgcrypto }, ...(kopia ? { loadDataDir: new Blob([kopia]) } : {}) });
    const b = new Baza(db, dir);
    try { await b.migruj(schemat, migracje); await b.poznaj(); } catch (e) { await db.close().catch(() => {}); throw e; }
    return b;
  }
  async migruj(schemat, migracje) {
    await this.db.exec(schemat);
    const mam = new Set((await this.db.query("select nazwa from renger.migracje")).rows.map(r => r.nazwa));
    for (const m of migracje) {
      if (mam.has(m.nazwa)) continue;
      await this.db.transaction(async tx => { await tx.exec(m.sql); await tx.query("insert into renger.migracje(nazwa, skrot) values ($1,$2)", [m.nazwa, sha(m.sql)]); });
    }
    // Serwer należy do jednej firmy: konta są tylko tutaj (bez trybu współdzielonego ze sklepem)
    await this.db.query("update public.sk_settings set value = '{\"shared\":false}' where key = 'system.auth'");
    const t = (await this.db.query("select tablename t from pg_publication_tables where pubname='supabase_realtime' and schemaname='public'")).rows;
    for (const { t: n } of t) await this.db.exec(`create or replace trigger renger_zmiana after insert or update or delete on public."${n}" for each row execute function renger.zmiana()`);
    this.nazywo = new Set(t.map(x => x.t));
  }
  /** Opis tabel, kluczy i funkcji – z niego powstają zapytania (nazwy od programu nigdy nie trafiają wprost do SQL). */
  async poznaj() {
    const q = async s => (await this.db.query(s)).rows;
    this.tabele = new Map();
    for (const r of await q(`select c.relname t, a.attname k, format_type(a.atttypid, a.atttypmod) typ from pg_class c join pg_namespace n on n.oid=c.relnamespace and n.nspname='public'
        join pg_attribute a on a.attrelid=c.oid and a.attnum>0 and not a.attisdropped where c.relkind in ('r','v','m','p') order by c.relname, a.attnum`)) {
      if (!this.tabele.has(r.t)) this.tabele.set(r.t, new Map()); this.tabele.get(r.t).set(r.k, r.typ); }
    this.fk = (await q(`select con.conname nazwa, c.relname z, f.relname "do", (select json_agg(a.attname order by x.o) from unnest(con.conkey) with ordinality x(n,o) join pg_attribute a on a.attrelid=con.conrelid and a.attnum=x.n) kz,
        (select json_agg(a.attname order by x.o) from unnest(con.confkey) with ordinality x(n,o) join pg_attribute a on a.attrelid=con.confrelid and a.attnum=x.n) kd
        from pg_constraint con join pg_class c on c.oid=con.conrelid join pg_class f on f.oid=con.confrelid join pg_namespace n on n.oid=c.relnamespace and n.nspname='public' where con.contype='f'`));
    this.funkcje = new Map();
    for (const f of await q(`select p.proname n, p.pronargs ile, p.pronargdefaults domyslne, p.proretset zbior, coalesce(p.proargnames,'{}') nazwy,
        (select coalesce(json_agg(format_type(t.o,null) order by t.i),'[]') from unnest(p.proargtypes::oid[]) with ordinality t(o,i)) typy, rt.typtype rt, rt.typname rn, p.prokind rodzaj
        from pg_proc p join pg_namespace ns on ns.oid=p.pronamespace and ns.nspname='public' join pg_type rt on rt.oid=p.prorettype where p.prokind='f' and rt.typname <> 'trigger'`)) {
      if (!this.funkcje.has(f.n)) this.funkcje.set(f.n, []);
      this.funkcje.get(f.n).push({ arg: f.nazwy.slice(0, f.ile).map((nazwa, i) => ({ nazwa, typ: f.typy[i], domyslny: i >= f.ile - f.domyslne })), zbior: f.zbior, pusta: f.rn === "void", wiersz: f.rt === "c" || f.rn === "record" });
    }
  }
  /** Transakcja z uprawnieniami osoby (rola bazy + dane tokenu). O dostępie decydują wyłącznie reguły RLS. */
  jako(claims, fn) {
    const rola = claims?.role === "service_role" ? "service_role" : claims?.sub ? "authenticated" : "anon";
    return this.db.transaction(async tx => {
      await tx.query("select set_config('request.jwt.claims', $1, true), set_config('role', $2, true)", [JSON.stringify(claims || { role: "anon" }), rola]);
      return fn(tx);
    });
  }
  /** Zapytania samego serwera (konta, sesje) – nigdy z danymi wstawionymi w tekst SQL. */
  async q(sql, p = []) { return (await this.db.query(sql, p)).rows; }
  tx(fn) { return this.db.transaction(fn); }
  async zamknij() { await this.db.close(); }
}
