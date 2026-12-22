// Serwer w trybie „sieć firmy” do prób aplikacji Android w CI. Użycie: node tests/serwer_dla_telefonu.mjs <plik z danymi próby>
import fs from "node:fs"; import os from "node:os"; import path from "node:path"; import { createRequire } from "node:module";
import { createClient } from "@supabase/supabase-js"; import { WebSocket } from "ws"; globalThis.WebSocket ??= WebSocket;
const req = createRequire(import.meta.url), { Silnik } = req("../dist/silnik.cjs"), dir = fs.mkdtempSync(path.join(os.tmpdir(), "renger-ci-"));
const s = new Silnik({ dir, zasoby: path.join(import.meta.dirname, "../dist"), szyfr: { zamknij: t => Buffer.from(t).toString("base64"), otworz: t => Buffer.from(t, "base64").toString() }, wersja: "proba", dziennik: () => {}, porty: { lokalny: 47817, siec: 47816, udp: 47815 } });
s.wczytaj = req; await s.start(); const c = createClient(s.baza_url, s.sek.publiczny, { auth: { persistSession: false } });
const f = async (n, body) => { const { data, error } = await c.functions.invoke(n, { body: { key: s.klucz, ...body } }); if (error) throw new Error(n + ": " + await error.context.text()); return data; };
for (const [email, role, full_name] of [["adam@renger.local", "komendant", "Adam Testowy"], ["patrol1@renger.local", "patrol", "Piotr Testowy"], ["ochrona1@renger.local", "ochrona", "Olga Testowa"]]) await f("start-konfiguracji", { action: "add", email, role, full_name, password: "Dobre-haslo-77", apps: [] });
const st = await f("serwer-lokalny", { action: "tryb", tryb: "siec" });
fs.writeFileSync(process.argv[2], JSON.stringify({ kod: st.kod, adres: "127.0.0.1" })); console.log("serwer działa, kod", st.kod);
