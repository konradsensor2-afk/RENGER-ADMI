import { PGlite as P } from "../../serwer-windows/node_modules/@electric-sql/pglite/dist/index.js";
export const zasoby = {};   // ustawia silnik.mjs: moduły wasm, pliki i zapisana baza
export const PGlite = { create: async (_, o) => P.create({ ...o, pgliteWasmModule: await zasoby.wasm, initdbWasmModule: await zasoby.initdb, fsBundle: zasoby.data, loadDataDir: zasoby.baza }) };
export const pgcrypto = { name: "pgcrypto", setup: async () => ({ bundlePath: new URL(zasoby.pgcrypto) }) };
