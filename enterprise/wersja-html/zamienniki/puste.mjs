// Części, których nie ma w przeglądarce: sieć, certyfikat, poczta
const nie = () => { throw new Error("To działa dopiero w programie zainstalowanym na komputerze (wersja HTML nie ma sieci ani poczty)."); };
export const PORT_LOKALNY = 0, PORT_SIEC = 0, PORT_UDP = 0, adresy = () => [], certyfikat = () => ({ cert: "", klucz: "" }), kodSerwera = () => "TEST-HTML-DEMO", odcisk = () => "", oglaszaj = nie;
export const ustawienia = nie, test = nie, odbierz = nie, wyslijKopie = nie, gunzipSync = nie, createServer = nie, createSocket = nie;
export const promisify = f => (...a) => new Promise((ok, zle) => f(...a, (e, w) => e ? zle(e) : ok(w)));
export default { createServer: nie, createSocket: nie, networkInterfaces: () => ({}) };
