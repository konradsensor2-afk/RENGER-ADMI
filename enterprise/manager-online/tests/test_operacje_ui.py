"""Automatyczny test interfejsu RENGER Operacje (Manager Online + Ochrona) – atrapa backendu, dane fikcyjne.
Uruchom: python3 -I test_operacje_ui.py"""
import pathlib, sys, json
from playwright.sync_api import sync_playwright
HERE = pathlib.Path(__file__).resolve().parent
PAGE = (HERE.parent / "operacje" / "index.html").as_uri()
MOCK = (HERE / "mock_operacje.js").read_text(encoding="utf-8")
OUT = HERE / "zrzuty"; OUT.mkdir(exist_ok=True)
results = []
def check(name, cond):
    results.append((name, bool(cond))); print(("OK   " if cond else "BŁĄD ") + name)
def calls(pg): return pg.evaluate("window.__mock.calls")

def open_page(br, init, vp={"width": 1280, "height": 800}, app=""):
    ctx = br.new_context(viewport=vp); pg = ctx.new_page()
    pg.route("**/supabase-js@2", lambda r: r.fulfill(body=MOCK, content_type="application/javascript"))
    pg.route("**/config.js", lambda r: r.fulfill(body="window.RENGER_CONFIG={supabaseUrl:'https://test.supabase.co',supabasePublishableKey:'sb_publishable_test'};", content_type="application/javascript"))
    pg.add_init_script("window.__mockInit=" + json.dumps(init)); pg.goto(PAGE + ("?app=" + app if app else "")); pg.wait_for_timeout(400)
    return ctx, pg

with sync_playwright() as p:
    exe = __import__('shutil').which('google-chrome')
    br = p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
    # Ochrona
    ctx, pg = open_page(br, {})
    check("01 ekran logowania", pg.is_visible("#viewLogin") and "SK NEXILIS POLAND" in pg.inner_text("#viewLogin"))
    pg.fill("#loginEmail", "jan.ochrona@sknexilis.test"); pg.fill("#loginPass", "Haslo-Testowe-123"); pg.click("#formLogin button[type=submit]"); pg.wait_for_timeout(500)
    nav = pg.inner_text("#nav")
    check("02 ochrona: menu Brama/Awizacje/Alarmy/Książka, bez Administrator Studio", all(x in nav for x in ["Brama", "Awizacje", "Alarmy", "Książka"]) and "Administrator Studio" not in nav)
    check("03 stan połączenia widoczny", "online" in pg.inner_text("#conn"))
    pg.click("#nav button[data-sec=gate]"); pg.wait_for_timeout(250)
    pg.fill("#plateInput", "ab-123 cd"); pg.click("#btnCheckPlate"); pg.wait_for_timeout(200)
    check("04 tablica awizowana (normalizacja ab-123 cd)", "POJAZD AWIZOWANY" in pg.inner_text("#plateVerdict"))
    pg.click("button[data-dec=wpuszczono]"); pg.wait_for_timeout(250)
    check("05 wjazd zapisany z decyzją ochrony", any(c[0] == "upsert" and c[1] == "sk_vehicle_movements" and c[2]["plate"] == "AB123CD" and c[2]["decision"] == "wpuszczono" and c[2].get("client_uuid") for c in calls(pg)))
    pg.fill("#plateInput", "KR 99999"); pg.press("#plateInput", "Enter"); pg.wait_for_timeout(200)
    check("06 brak awizacji – ostrzeżenie", "BRAK AWIZACJI" in pg.inner_text("#plateVerdict"))
    check("07 lista pojazdów na terenie", "KR11111" in pg.inner_text("#onSiteBody"))
    pg.screenshot(path=str(OUT / "11_ochrona_brama.png"))
    pg.click("#nav button[data-sec=awiz]"); pg.wait_for_timeout(250)
    check("08 awizacja z e-maila do uzupełnienia oznaczona", "uzupełnij" in pg.inner_text("#awizBody"))
    pg.fill("#awCompany", "Serwis Wind"); pg.fill("#awPlates", "rsw 5555, ks 1"); pg.fill("#awPersons", "Jan Serwisant; P-77"); pg.click("#formAwiz button[type=submit]"); pg.wait_for_timeout(250)
    up = [c for c in calls(pg) if c[0] == "upsert" and c[1] == "sk_awizacje"]
    check("09 ręczna awizacja: tablice znormalizowane, przepustka", up and up[-1][2]["plates"] == ["RSW5555", "KS1"] and up[-1][2]["persons"][0] == {"name": "Jan Serwisant", "pass": "P-77"})
    pg.screenshot(path=str(OUT / "12_ochrona_awizacje.png"))
    pg.click("#nav button[data-sec=fire]"); pg.wait_for_timeout(200)
    check("10 informacja: brak sterowania SSP", "Nie steruje systemem sygnalizacji pożaru" in pg.inner_text("#sec-fire"))
    pg.fill("#fiLoc", "Hala A"); pg.fill("#fiZone", "Strefa 3"); pg.select_option("#fiType", "alarm_wstepny"); pg.click("#formFire button[type=submit]"); pg.wait_for_timeout(250)
    check("11 rejestracja alarmu pożarowego", any(c[1] == "sk_fire_alarms" and c[2]["location"] == "Hala A" for c in calls(pg)))
    # Offline: wpis do książki trafia do kolejki, po powrocie sieci jest wysyłany
    pg.click("#nav button[data-sec=book]"); pg.wait_for_timeout(200)
    ctx.set_offline(True); pg.wait_for_timeout(200)
    check("12 tryb offline widoczny", "OFFLINE" in pg.inner_text("#conn"))
    n_before = len([c for c in calls(pg) if c[1] == "sk_duty_book"])
    pg.fill("#bkBody", "Obchód bez uwag"); pg.click("#formBook button[type=submit]"); pg.wait_for_timeout(250)
    check("13 wpis offline zapisany w kolejce", pg.evaluate("JSON.parse(localStorage.getItem('renger_outbox_v1')).length") == 1 and "w kolejce" in pg.inner_text("#conn"))
    ctx.set_offline(False); pg.wait_for_timeout(600)
    sent = [c for c in calls(pg) if c[1] == "sk_duty_book"]
    check("14 po odzyskaniu sieci kolejka wysłana", len(sent) == n_before + 1 and pg.evaluate("JSON.parse(localStorage.getItem('renger_outbox_v1')).length") == 0)
    pg.click("#nav button[data-sec=cmd]"); pg.wait_for_timeout(250)
    check("15 ochrona nie widzi formularza nowego polecenia", pg.is_hidden("#formCmd"))
    pg.click("button[data-to=odebrane]"); pg.wait_for_timeout(200)
    check("16 potwierdzenie odbioru polecenia z kontrolą wersji", any(c[0] == "rpc" and c[1] == "sk_command_set_status" and c[2]["p_status"] == "odebrane" and c[2]["p_expected_version"] == 1 for c in calls(pg)))
    ctx.close()
    # Komendant
    ctx, pg = open_page(br, {"loggedIn": True, "role": "komendant"})
    check("17 Komendant: Manager Online", "MANAGER ONLINE" in pg.inner_text("#roleLabel") and "Administrator Studio" not in pg.inner_text("#nav"))
    pg.click("#nav button[data-sec=cmd]"); pg.wait_for_timeout(300)
    pg.select_option("#cmTemplate", "t1"); pg.select_option("#cmTo", "role:patrol"); pg.click("#formCmd button[type=submit]"); pg.wait_for_timeout(250)
    ins = [c for c in calls(pg) if c[0] == "insert" and c[1] == "sk_commands"]
    check("18 polecenie z szablonu do patrolu z terminem", ins and ins[-1][2]["title"] == "Sprawdź oświetlenie" and ins[-1][2]["recipient_role"] == "patrol" and ins[-1][2]["due_at"])
    pg.screenshot(path=str(OUT / "13_komendant_polecenia.png"))
    pg.click("#nav button[data-sec=rep]"); pg.wait_for_timeout(200); pg.select_option("#rpMod", "awizacje"); pg.click("#btnRep"); pg.wait_for_timeout(300)
    check("25 raport awizacji ze statystyką", "Firma Testowa" in pg.inner_text("#repBody") and "razem" in pg.inner_text("#repStats"))
    with pg.expect_download() as dl:
        pg.click("#btnRepCsv")
    check("26 eksport CSV", dl.value.suggested_filename.startswith("RENGER_awizacje_"))
    ctx.close()
    # Patrol – ograniczone menu, SOS
    ctx, pg = open_page(br, {"loggedIn": True, "role": "patrol"}, {"width": 390, "height": 844})
    nav = pg.inner_text("#nav")
    check("19 patrol: bez Bramy i Awizacji", "Brama" not in nav and "Awizacje" not in nav and "Polecenia" in nav)
    pg.click("#nav button[data-sec=msg]"); pg.wait_for_timeout(250)
    pg.on("dialog", lambda d: d.accept())
    pg.click("#btnSos"); pg.wait_for_timeout(300)
    check("20 SOS wysłany", any(c[1] == "sk_sos" for c in calls(pg)))
    pg.screenshot(path=str(OUT / "14_patrol_telefon.png"))
    ctx.close()
    # RC 1.3: pliki przez storage-gateway + zgodność wstecz (funkcja niewdrożona → Supabase Storage)
    ctx, pg = open_page(br, {"loggedIn": True, "role": "komendant"})
    pg.evaluate("window.open = (u) => { window.__opened = u; return null; }")
    r = pg.evaluate("""async () => { const f = new File(["%PDF-1.4"], "p.pdf", { type: "application/pdf" });
      const e1 = await fileUpload("pdf_documents", "u-me/procedury/p1_v1.pdf", f); await fileOpen("pdf_documents", "u-me/procedury/p1_v1.pdf");
      const opened1 = window.__opened; window.__mock.noGateway = true;
      const e2 = await fileUpload("pdf_documents", "u-me/procedury/p1_v2.pdf", f); await fileOpen("pdf_documents", "u-me/procedury/p1_v2.pdf");
      return { e1: e1 && e1.message, e2: e2 && e2.message, opened1, opened2: window.__opened, calls: window.__mock.calls.filter(c => ["fn","upload","signed"].includes(c[0])) }; }""")
    check("27 PDF zapisany przez storage-gateway (PUT) i otwarty z magazynu", r["e1"] is None and ["fn", "storage-gateway?op=put&category=pdf_documents&key=u-me%2Fprocedury%2Fp1_v1.pdf", "PUT"] in r["calls"] and r["opened1"].startswith("blob:"))
    check("28 bez wdrożonej funkcji – zgodność wstecz (Supabase Storage)", r["e2"] is None and ["upload", "u-me/procedury/p1_v2.pdf"] in r["calls"] and ["signed", "u-me/procedury/p1_v2.pdf"] in r["calls"])
    ctx.close()
    # Super Admin bez 2FA
    ctx, pg = open_page(br, {"loggedIn": True, "role": "super_admin", "aal": "aal1", "next": "aal1"})
    check("21 Super Admin bez 2FA zablokowany", pg.is_visible("#viewDenied") and "2FA" in pg.inner_text("#deniedText"))
    ctx.close()
    # RC 1.4
    ctx, pg = open_page(br, {}, app="ochrona")
    check("40 Ochrona: brak pola hasła, jest kod", pg.query_selector("#loginPass") is None and pg.is_visible("#loginCode") and "RENGER Ochrona" in pg.inner_text("#viewLogin"))
    check("41 brak ekranu wpisywania adresu Supabase", pg.query_selector("#cfgUrl") is None)
    pg.fill("#loginEmail", "jan.ochrona@sknexilis.test"); pg.click("#btnSendCode"); pg.wait_for_timeout(150)
    check("42 wysłanie kodu nie zakłada nowych kont", [c for c in calls(pg) if c[0] == "otp-send"][0][2] == {"shouldCreateUser": False})
    pg.fill("#loginCode", "999999"); pg.press("#loginCode", "Enter"); pg.wait_for_timeout(200)
    check("43 zły kod odrzucony", "Kod nieprawidłowy" in pg.inner_text("#loginMsg"))
    pg.fill("#loginCode", "123 456"); pg.click("#formLogin button[type=submit]"); pg.wait_for_timeout(500)
    check("44 logowanie kodem i sesja serwera firmowego", pg.is_visible("#viewApp") and any(c[0] == "fn" and c[1] == "most-logowania" for c in calls(pg)))
    pg.click("#nav button[data-sec=awiz]"); pg.wait_for_timeout(250); pg.click("button[data-aview]"); pg.wait_for_timeout(150)
    v = pg.inner_text("#awizView")
    check("45 awizacja w układzie firmowym", all(x in v for x in ["Visitor Access Request Form", "Adam Kierowca", "Firma Testowa", "AB123CD", "SCANIA", "P-12", "TEST-1", "Tylko z opiekunem", "Access Period", "For Security Officer Use Only"]))
    check("46 treść z e-maila nie wykonuje się jako HTML", "<b>testowa</b>" in v)
    pg.set_viewport_size({"width": 1280, "height": 1250}); pg.locator("#awizView").screenshot(path=str(OUT / "30_awizacja_formularz.png"))
    pg.click("button[data-av=edit]"); check("47 edycja wypełnia pola formularza", pg.input_value("#awMobile") == "+48 000" and pg.input_value("#awDoc") == "TEST-1")
    pg.click("#nav button[data-sec=cargo]"); pg.wait_for_timeout(250); pg.click("button[data-cg]"); pg.wait_for_timeout(250)
    v = pg.inner_text("#cargoView")
    check("48 kontrola paki: wynik, uwagi, opis AI bez HTML", all(x in v for x in ["TST0001", "PODEJRZANE", "przykryta plandeka", "Brakuje <beczki>.", "czerwona beczka"]))
    check("49 zaznaczona strefa zmiany", pg.locator("#cargoView i").count() == 1)
    pg.screenshot(path=str(OUT / "31_kontrola_paki.png")); ctx.close()
    ctx, pg = open_page(br, {"loggedIn": True, "noServer": True}); check("50 bez serwera firmowego nic nie jest zapisywane", pg.is_visible("#viewSerwer") and "nie jest jeszcze podłączony" in pg.inner_text("#serwerText")); ctx.close()
    ctx, pg = open_page(br, {"loggedIn": True, "bridgeDenied": True}); check("51 blokada konta odcina serwer", pg.is_visible("#viewDenied")); ctx.close()
    ctx, pg = open_page(br, {"loggedIn": True, "blocked": True}); check("52 zablokowane konto bez dostępu", pg.is_visible("#viewDenied")); ctx.close()
    ctx, pg = open_page(br, {"role": "komendant"}, app="manager"); check("53 Manager: hasło albo kod", pg.is_visible("#loginPass") and pg.is_visible("#btnMode")); ctx.close()
    br.close()
bad = [n for n, ok in results if not ok]
print(f"\nZaliczone: {len(results)-len(bad)}/{len(results)}")
sys.exit(1 if bad else 0)
