"""RC 1.3 – film instruktażowy „Server Configuration” (nagranie demonstracyjne).
Prawdziwy interfejs Administrator Studio, ATRAPA serwera (dane fikcyjne) – nie jest to nagranie wdrożenia u klienta.
Użycie: python3 -I nagraj_rc13.py <katalog_wyjściowy>   (playwright + chrome, ffmpeg)"""
import sys, json, pathlib, shutil, subprocess
from playwright.sync_api import sync_playwright
ROOT = pathlib.Path(__file__).resolve().parents[1]
PAGE = (ROOT / "manager-online" / "admin-studio" / "index.html").as_uri()
MOCK = (ROOT / "manager-online" / "tests" / "mock_supabase.js").read_text(encoding="utf-8")
OUT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "."); OUT.mkdir(parents=True, exist_ok=True)
TMP = OUT / "_webm"; TMP.mkdir(exist_ok=True)
subs = []; t = [0.0]
CAP_JS = """(t) => { let d = document.getElementById('__cap'); if (!d) { d = document.createElement('div'); d.id='__cap';
  d.style.cssText='position:fixed;left:50%;bottom:28px;transform:translateX(-50%);max-width:84%;z-index:99999;background:#000c;color:#fff;font:600 21px Segoe UI,Arial;padding:12px 20px;border-radius:12px;border-left:5px solid #ff5a1f;text-align:center';
  document.body.appendChild(d);} d.textContent = t; d.style.display = t ? 'block' : 'none'; }"""

def say(pg, text, secs):
    pg.evaluate(CAP_JS, text); subs.append((t[0], t[0] + secs, text)); pg.wait_for_timeout(int(secs * 1000)); t[0] += secs

def srt_time(s):
    ms = int(round(s * 1000)); return f"{ms // 3600000:02}:{ms // 60000 % 60:02}:{ms // 1000 % 60:02},{ms % 1000:03}"

with sync_playwright() as p:
    exe = shutil.which("google-chrome")
    br = p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
    ctx = br.new_context(viewport={"width": 1366, "height": 768}, record_video_dir=str(TMP), record_video_size={"width": 1366, "height": 768})
    pg = ctx.new_page()
    pg.route("**/supabase-js@2", lambda r: r.fulfill(body=MOCK, content_type="application/javascript"))
    pg.route("**/config.js", lambda r: r.fulfill(body="window.RENGER_CONFIG={supabaseUrl:'https://renger.sknexilis.test',supabasePublishableKey:'sb_publishable_demo'};", content_type="application/javascript"))
    pg.add_init_script("window.__mockInit=" + json.dumps({"noUrl": True, "infraMode": "supabase_cloud"}))
    pg.goto(PAGE); pg.wait_for_timeout(400)
    say(pg, "RENGER RC 1.3 · Server Configuration – nagranie demonstracyjne (dane fikcyjne)", 4)
    pg.fill("#loginEmail", "adam.test@sknexilis.test"); pg.fill("#loginPass", "Haslo-Testowe-123")
    say(pg, "Logowanie Super Administratora: e-mail, hasło…", 3); pg.click("#formLogin button[type=submit]"); pg.wait_for_timeout(400)
    pg.fill("#mfaCode", "123456"); say(pg, "…i kod 2FA z aplikacji uwierzytelniającej", 3); pg.click("#formMfa button[type=submit]"); pg.wait_for_timeout(600)
    pg.click("#nav button[data-sec=server]"); pg.wait_for_timeout(600)
    say(pg, "Przy pierwszym uruchomieniu otwiera się kreator konfiguracji serwera", 4)
    pg.click("label.mode:has(input[name=wizMode][value=hybrid])")
    say(pg, "Krok 1: rodzaj infrastruktury – tu tryb hybrydowy (baza w jednym miejscu, pliki w wybranych magazynach)", 5)
    pg.click("#btnWizNext"); pg.wait_for_timeout(300)
    pg.fill("#wzUrl", "https://renger.sknexilis.test"); pg.select_option("#wzHttps", "internal_ca"); pg.fill("#wzKey", "sb_publishable_demo")
    say(pg, "Krok 2: adres serwera (tylko HTTPS), certyfikat i klucz PUBLICZNY – nigdy klucz serwisowy", 5)
    pg.click("#btnWizNext"); pg.wait_for_timeout(300); pg.select_option("#wzStore", "t-nas")
    say(pg, "Krok 3: magazyn domyślny – firmowy NAS przez RENGER Storage Agent", 4)
    pg.click("#btnWizNext"); pg.wait_for_timeout(300); say(pg, "Krok 4: kopie zapasowe – codziennie o 2:00, 14 ostatnich kopii", 4)
    pg.click("#btnWizNext"); pg.wait_for_timeout(300); say(pg, "Krok 5: podsumowanie. Zapis wymaga świeżego kodu 2FA", 4)
    pg.click("#btnWizNext"); pg.wait_for_timeout(300); pg.fill("#srvMfaCode", "123456"); pg.wait_for_timeout(600)
    pg.click("#formSrvMfa button[type=submit]"); pg.wait_for_timeout(800)
    say(pg, "Pulpit serwera: stan bazy i API, magazyny online, błędy z 24 h, ważność certyfikatu", 5)
    pg.click("#srvTabs button[data-st=stores]"); pg.wait_for_timeout(500)
    say(pg, "Magazyny: Supabase Storage, NAS / SMB, Cloudflare R2 – ze stanem i wolnym miejscem", 4)
    pg.click("button[data-stest=t-nas]"); pg.wait_for_timeout(700)
    say(pg, "Test NAS: zapis → odczyt → zgodność SHA-256 → brak dostępu publicznego → usunięcie", 5)
    pg.click("button[data-stest=t-r2]"); pg.wait_for_timeout(700)
    say(pg, "Test R2 ze złym kluczem: błąd widoczny od razu i zapisany w historii błędów", 4)
    pg.select_option("#stKind", "azure_blob"); pg.fill("#stName", "Azure Dokumenty"); pg.fill("#stSecret", "AZURE_DOCS")
    pg.fill("#stFields [data-cfg=account]", "sknexilisdocs"); pg.fill("#stFields [data-cfg=container]", "renger-pdf")
    pg.locator("#formStore").scroll_into_view_if_needed()
    say(pg, "Nowy magazyn: podajesz tylko parametry jawne i NAZWĘ sekretu – klucz ustawia informatyk na serwerze", 6)
    pg.click("#srvTabs button[data-st=routes]"); pg.wait_for_timeout(500)
    say(pg, "Miejsca zapisu: każda kategoria danych osobno, z okresem przechowywania (RODO)", 5)
    say(pg, "Awizacje, konta, patrole i wiadomości to rekordy bazy – NAS nie zastępuje bazy danych", 5)
    pg.select_option("tr[data-cat=incident_photos] .rt-target", "t-sb"); pg.click("button[data-rsave=incident_photos]"); pg.wait_for_timeout(400)
    say(pg, "Zmiana magazynu z plikami uruchamia migrację z weryfikacją SHA-256", 4)
    pg.fill("#srvMfaCode", "123456"); pg.click("#formSrvMfa button[type=submit]"); pg.wait_for_timeout(700)
    say(pg, "Trasa przełącza się dopiero po zweryfikowaniu wszystkich plików", 4)
    pg.click("#srvTabs button[data-st=bkp]"); pg.wait_for_timeout(500)
    say(pg, "Kopie zapasowe: harmonogram, a przywracanie serwera – skrypt przywroc.sh z kontrolą SHA-256", 5)
    pg.click("#srvTabs button[data-st=errors]"); pg.wait_for_timeout(500); say(pg, "Historia błędów i ostrzeżeń serwera", 3)
    pg.click("#srvTabs button[data-st=io]"); pg.wait_for_timeout(500)
    say(pg, "Eksport i import konfiguracji – zawsze bez sekretów", 4)
    say(pg, "RENGER SECURITY ENTERPRISE · SK NEXILIS POLAND · By CCTVG", 3)
    pg.evaluate(CAP_JS, ""); pg.wait_for_timeout(300)
    video = pg.video.path(); ctx.close(); br.close()

name = "05_RENGER_SERVER_CONFIGURATION_DEMO"
(OUT / f"{name}.srt").write_text("\n".join(f"{i}\n{srt_time(a)} --> {srt_time(b)}\n{txt}\n" for i, (a, b, txt) in enumerate(subs, 1)), encoding="utf-8")
(OUT / f"{name}_LEKTOR.txt").write_text("\n".join(txt for _, _, txt in subs) + "\n", encoding="utf-8")
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(video), "-c:v", "libx264", "-preset", "veryfast", "-crf", "23",
                "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(OUT / f"{name}.mp4")], check=True)
shutil.rmtree(TMP)
print("Film:", OUT / f"{name}.mp4", f"{t[0]:.0f} s")
