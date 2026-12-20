"""Automatyczny test interfejsu Administrator Studio (atrapa backendu, dane fikcyjne).
Uruchom: python3 -I test_admin_studio_ui.py  (wymaga: pip install playwright && playwright install chromium)
Nie zastępuje testu na prawdziwym projekcie Supabase – patrz TESTY.md."""
import pathlib, sys, json
from playwright.sync_api import sync_playwright
HERE = pathlib.Path(__file__).resolve().parent
PAGE = (HERE.parent / "admin-studio" / "index.html").as_uri()
MOCK = (HERE / "mock_supabase.js").read_text(encoding="utf-8")
OUT = HERE / "zrzuty"; OUT.mkdir(exist_ok=True)
results = []
def check(name, cond):
    results.append((name, bool(cond))); print(("OK   " if cond else "BŁĄD ") + name)

def open_page(browser, init, viewport, with_config=True):
    pg = browser.new_page(viewport=viewport)
    pg.route("**/supabase-js@2", lambda r: r.fulfill(body=MOCK, content_type="application/javascript"))
    pg.route("**/config.js", lambda r: r.fulfill(body=("window.RENGER_CONFIG={supabaseUrl:'https://test.supabase.co',supabasePublishableKey:'sb_publishable_test'};" if with_config else ""), content_type="application/javascript"))
    pg.add_init_script("window.__mockInit=" + json.dumps(init))
    pg.goto(PAGE); pg.wait_for_timeout(300)
    return pg

with sync_playwright() as p:
    br = p.chromium.launch()
    # 1. Pierwsze uruchomienie bez konfiguracji – klucz serwisowy odrzucony
    pg = open_page(br, {}, {"width": 1280, "height": 800}, with_config=False)
    check("01 ekran pierwszego uruchomienia", pg.is_visible("#viewConfig"))
    pg.fill("#cfgUrl", "https://test.supabase.co"); pg.fill("#cfgKey", "sb_secret_abc"); pg.click("#btnCfgSave")
    check("02 klucz service_role/secret odrzucony", "serwisowy" in pg.inner_text("#cfgMsg"))
    pg.close()
    # 2. Logowanie Adama + 2FA
    pg = open_page(br, {}, {"width": 1280, "height": 800})
    check("03 ekran logowania z marką", pg.is_visible("#viewLogin") and "SK NEXILIS POLAND" in pg.inner_text("#viewLogin") and "By CCTVG" in pg.inner_text("#viewLogin"))
    pg.fill("#loginEmail", "adam.test@sknexilis.test"); pg.fill("#loginPass", "zle"); pg.click("#formLogin button[type=submit]"); pg.wait_for_timeout(200)
    check("04 błędne hasło – komunikat", "Błędny e-mail lub hasło" in pg.inner_text("#loginMsg"))
    pg.fill("#loginPass", "Haslo-Testowe-123"); pg.click("#formLogin button[type=submit]"); pg.wait_for_timeout(300)
    check("05 po haśle wymagany kod 2FA", pg.is_visible("#viewMfa"))
    pg.fill("#mfaCode", "000000"); pg.click("#formMfa button[type=submit]"); pg.wait_for_timeout(200)
    check("06 zły kod 2FA odrzucony", "nieprawidłowy" in pg.inner_text("#mfaMsg"))
    pg.fill("#mfaCode", "123456"); pg.click("#formMfa button[type=submit]"); pg.wait_for_timeout(400)
    check("07 panel otwarty po 2FA", pg.is_visible("#viewApp"))
    check("08 powitanie 'Witaj, Adam!'", pg.inner_text("#welcomeName") == "Witaj, Adam!")
    check("09 ostrzeżenie: tylko 1 Super Admin", "dwa niezależne konta" in pg.inner_text("#kpis"))
    pg.screenshot(path=str(OUT / "01_pulpit_laptop.png"))
    # 3. Zmiana roli – operacja krytyczna
    pg.click("#nav button[data-sec=users]"); pg.wait_for_timeout(200)
    check("10 lista użytkowników", pg.locator("#usersBody tr").count() == 2)
    pg.select_option("select[data-role='u-pat']", "ochrona")
    pg.click("button[data-act=role][data-id='u-pat']")
    check("11 okno potwierdzenia operacji krytycznej", pg.is_visible("#critModal"))
    pg.fill("#critConfirm", "zly@adres"); pg.click("#formCrit button[type=submit]"); pg.wait_for_timeout(200)
    check("12 zły e-mail potwierdzenia odrzucony", "nie zgadza" in pg.inner_text("#critMsg"))
    pg.fill("#critConfirm", "patrol1@sknexilis.test"); pg.fill("#critCode", "123456"); pg.click("#formCrit button[type=submit]"); pg.wait_for_timeout(300)
    calls = pg.evaluate("window.__mock.calls")
    check("13 rola zmieniona przez RPC sk_admin_set_role", any(c[0] == "rpc" and c[1] == "sk_admin_set_role" and c[2]["p_role"] == "ochrona" for c in calls) and pg.is_hidden("#critModal"))
    pg.screenshot(path=str(OUT / "02_uzytkownicy_laptop.png"))
    # 4. Zaproszenie przez funkcję Edge
    pg.click("#nav button[data-sec=invites]"); pg.fill("#invEmail", "Drugi.Admin@sknexilis.test"); pg.select_option("#invRole", "super_admin")
    pg.click("#formInvite button[type=submit]"); pg.wait_for_timeout(300)
    calls = pg.evaluate("window.__mock.calls")
    check("14 zaproszenie wysłane funkcją admin-invite (e-mail małymi literami)", any(c[0] == "fn" and c[1] == "admin-invite" and c[2]["email"] == "drugi.admin@sknexilis.test" for c in calls))
    for sec in ["devices", "mail", "config", "audit", "security"]:
        pg.click(f"#nav button[data-sec={sec}]"); pg.wait_for_timeout(150)
        check(f"15 sekcja {sec} wyświetla się bez błędu", pg.is_visible(f"#sec-{sec}"))
    pg.click("#nav button[data-sec=devices]"); pg.wait_for_timeout(150); pg.screenshot(path=str(OUT / "03_urzadzenia_laptop.png"))
    # Poczta
    pg.click("#nav button[data-sec=mail]"); pg.wait_for_timeout(250)
    check("28 rejestr poczty: przyjęta i odrzucona wiadomość", "awizacja utworzona" in pg.inner_text("#inboxBody") and "spoza listy" in pg.inner_text("#inboxBody"))
    pg.click("#btnMailTest"); pg.wait_for_timeout(200)
    check("29 test połączenia ze skrzynką", "nieprzeczytane 2" in pg.inner_text("#mailMsg"))
    pg.click("#btnMailRun"); pg.wait_for_timeout(200)
    check("30 odbiór poczty na żądanie – podsumowanie", "przyjęte 1" in pg.inner_text("#mailMsg") and "odrzucone 1" in pg.inner_text("#mailMsg"))
    pg.screenshot(path=str(OUT / "07_poczta_laptop.png"))
    # Aplikacja Android – QR z czasowym linkiem
    pg.click("#nav button[data-sec=android]"); pg.wait_for_timeout(250)
    check("31 lista wgranych APK", "RENGER_ANDROID_" in pg.inner_text("#apkBody"))
    pg.select_option("#apkDays", "7"); pg.click("button[data-qr]"); pg.wait_for_timeout(250)
    calls = pg.evaluate("window.__mock.calls")
    check("32 czasowy link 7 dni i kod QR", any(c[0] == "signed" and c[2] == 7 * 86400 for c in calls) and pg.is_visible("#qrBox"))
    dark = pg.evaluate("(() => { const d = document.getElementById('qrCanvas').getContext('2d').getImageData(0,0,320,320).data; let n=0; for (let i=0;i<d.length;i+=4) if (d[i]<50) n++; return n; })()")
    check("33 kod QR narysowany", dark > 5000)
    with pg.expect_download() as dl:
        pg.click("#btnQrPng")
    check("34 pobranie QR_ANDROID.png", dl.value.suggested_filename == "QR_ANDROID.png")
    dl.value.save_as(str(OUT / "QR_ANDROID_test.png"))
    pg.screenshot(path=str(OUT / "08_android_qr.png"))
    # Kreator
    pg.click("#nav button[data-sec=builder]"); pg.wait_for_timeout(250)
    check("19 kreator: lista kategorii", "Usterka" in pg.inner_text("#builderBody"))
    pg.fill("#bf_name", "Kradzież"); pg.click("#btnBuilderSave"); pg.wait_for_timeout(200)
    calls = pg.evaluate("window.__mock.calls")
    check("20 kreator: dodanie kategorii", any(c[0] == "insert" and c[1] == "sk_event_categories" and c[2]["name"] == "Kradzież" for c in calls))
    pg.click("button[data-bk=routepoints]"); pg.wait_for_timeout(250)
    check("21 kreator: punkty tras z listą tras i punktów NFC", "Obchód nocny" in pg.inner_html("#bf_route_id") and "Brama główna" in pg.inner_html("#bf_checkpoint_id"))
    pg.click("button[data-bk=forms]"); pg.wait_for_timeout(200)
    pg.fill("#bf_name", "Zgłoszenie usterki"); pg.fill("#bf_fields", "[nie json"); pg.click("#btnBuilderSave"); pg.wait_for_timeout(150)
    check("22 kreator: błędny JSON wykryty", "JSON" in pg.inner_text("#builderMsg"))
    pg.screenshot(path=str(OUT / "05_kreator_laptop.png"))
    # Kopie
    pg.click("#nav button[data-sec=backup]"); pg.wait_for_timeout(200)
    check("23 lista kopii zapasowych (ręczna + z harmonogramu)", pg.locator("#backupBody tr").count() == 2)
    pg.click("#btnBackupNow"); pg.wait_for_timeout(300)
    check("24 wykonanie kopii przez funkcję admin-backup", "Kopia gotowa" in pg.inner_text("#backupMsg"))
    with pg.expect_download() as dl:
        pg.click("#btnCfgExport")
    check("25 eksport konfiguracji do pliku", dl.value.suggested_filename.startswith("RENGER_konfiguracja_"))
    # Diagnostyka
    pg.click("#nav button[data-sec=diag]"); pg.wait_for_timeout(400)
    txt = pg.inner_text("#diagChecks")
    check("26 diagnostyka: baza, Realtime, funkcje Edge", "ms" in txt and "połączony" in txt and "działają" in txt)
    check("27 diagnostyka: urządzenia", "Telefon 1" in pg.inner_text("#diagDevBody"))
    pg.screenshot(path=str(OUT / "06_diagnostyka_laptop.png"))
    pg.close()
    # 5. Telefon
    pg = open_page(br, {"loggedIn": True, "aal": "aal2"}, {"width": 390, "height": 844})
    check("16 widok telefonu – panel i dolny pasek", pg.is_visible("#viewApp") and pg.is_visible("#nav"))
    pg.screenshot(path=str(OUT / "04_pulpit_telefon.png"))
    pg.close()
    # 6. Komendant nie wchodzi do Studio
    pg = open_page(br, {"loggedIn": True, "aal": "aal2", "role": "komendant"}, {"width": 1280, "height": 800})
    check("17 Komendant – brak dostępu do Administrator Studio", pg.is_visible("#viewDenied") and "Manager Online" in pg.inner_text("#deniedText"))
    pg.close()
    # 7. Bez 2FA skonfigurowanego – wymuszenie konfiguracji
    pg = open_page(br, {"loggedIn": True, "aal": "aal1", "factor": False}, {"width": 1280, "height": 800})
    check("18 konto bez 2FA musi je skonfigurować", pg.is_visible("#viewMfa") and pg.is_visible("#mfaEnroll"))
    pg.close(); br.close()
bad = [n for n, ok in results if not ok]
print(f"\nZaliczone: {len(results)-len(bad)}/{len(results)}")
sys.exit(1 if bad else 0)
