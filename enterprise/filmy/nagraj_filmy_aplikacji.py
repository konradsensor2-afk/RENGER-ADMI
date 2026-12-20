"""Filmy instruktażowe: RENGER Ochrona, RENGER Manager (nagrania prawdziwego interfejsu z ATRAPĄ serwera, dane fikcyjne)
oraz RENGER NFC Patrol (INSTRUKCJA ILUSTROWANA – schematy ekranów; APK nie jest jeszcze zbudowany, więc nie ma czego nagrać).
Użycie: python3 -I nagraj_filmy_aplikacji.py <katalog_wyjściowy>   (playwright + chrome, ffmpeg)"""
import sys, json, pathlib, shutil, subprocess, html
from playwright.sync_api import sync_playwright
ROOT = pathlib.Path(__file__).resolve().parents[1]
OPS = (ROOT / "manager-online" / "operacje" / "index.html").as_uri()
MOCK = (ROOT / "manager-online" / "tests" / "mock_operacje.js").read_text(encoding="utf-8")
OUT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 and __name__ == "__main__" else ".")
CAP_JS = """(t) => { let d = document.getElementById('__cap'); if (!d) { d = document.createElement('div'); d.id='__cap';
  d.style.cssText='position:fixed;left:50%;bottom:26px;transform:translateX(-50%);max-width:86%;z-index:99999;background:#000c;color:#fff;font:600 21px Segoe UI,Arial;padding:12px 20px;border-radius:12px;border-left:5px solid #ff5a1f;text-align:center;pointer-events:none';
  document.body.appendChild(d);} d.textContent = t; d.style.display = t ? 'block' : 'none'; }"""

def srt_time(s):
    ms = int(round(s * 1000)); return f"{ms // 3600000:02}:{ms // 60000 % 60:02}:{ms // 1000 % 60:02},{ms % 1000:03}"

class Film:
    def __init__(self, br, name, viewport, init=None, page=OPS, mock=True):
        self.name, self.subs, self.t = name, [], 0.0
        self.tmp = OUT / f"_{name}"; self.tmp.mkdir(exist_ok=True)
        self.ctx = br.new_context(viewport=viewport, record_video_dir=str(self.tmp), record_video_size=viewport)
        self.pg = self.ctx.new_page()
        if mock:
            self.pg.route("**/supabase-js@2", lambda r: r.fulfill(body=MOCK, content_type="application/javascript"))
            self.pg.route("**/config.js", lambda r: r.fulfill(body="window.RENGER_CONFIG={supabaseUrl:'https://renger.sknexilis.test',supabasePublishableKey:'sb_publishable_demo'};", content_type="application/javascript"))
            self.pg.add_init_script("window.__mockInit=" + json.dumps(init or {}))
        if page: self.pg.goto(page)
        self.pg.wait_for_timeout(500)
    def say(self, text, secs):
        self.pg.evaluate(CAP_JS, text); self.subs.append((self.t, self.t + secs, text))
        self.pg.wait_for_timeout(int(secs * 1000)); self.t += secs
    def wait(self, ms): self.pg.wait_for_timeout(ms); self.t += ms / 1000
    def close(self):
        self.pg.evaluate(CAP_JS, ""); self.pg.wait_for_timeout(300)
        video = self.pg.video.path(); self.ctx.close()
        (OUT / f"{self.name}.srt").write_text("\n".join(f"{i}\n{srt_time(a)} --> {srt_time(b)}\n{t}\n" for i, (a, b, t) in enumerate(self.subs, 1)), encoding="utf-8")
        (OUT / f"{self.name}_LEKTOR.txt").write_text("\n".join(t for _, _, t in self.subs) + "\n", encoding="utf-8")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(video), "-c:v", "libx264", "-preset", "veryfast", "-crf", "23",
                        "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(OUT / f"{self.name}.mp4")], check=True)
        shutil.rmtree(self.tmp); print("Film:", self.name, f"{self.t:.0f} s")

def ochrona(br):
    f = Film(br, "06_RENGER_OCHRONA_INSTRUKCJA", {"width": 1366, "height": 768}); pg = f.pg
    f.say("RENGER Ochrona – instrukcja dla stanowiska ochrony (nagranie demonstracyjne, dane fikcyjne)", 4)
    pg.fill("#loginEmail", "jan.ochrona@sknexilis.test"); pg.fill("#loginPass", "Haslo-Testowe-123")
    f.say("Logowanie: służbowy e-mail i hasło. Konto zakłada Super Administrator", 4)
    pg.click("#formLogin button[type=submit]"); f.wait(700)
    f.say("Pulpit: najważniejsze liczby zmiany. Na górze stan połączenia i ostatnia synchronizacja", 5)
    pg.click("#nav button[data-sec=gate]"); f.wait(500)
    pg.fill("#plateInput", "ab-123 cd"); f.say("Brama: wpisz numer tablicy – wielkość liter, spacje i myślniki nie mają znaczenia", 4)
    pg.click("#btnCheckPlate"); f.wait(400)
    f.say("Zielony komunikat: pojazd awizowany – widać firmę i ważność awizacji", 4)
    pg.click("button[data-dec=wpuszczono]"); f.wait(400)
    f.say("Decyzję podejmuje ochrona: Wpuszczono – wjazd zapisany z godziną i nazwiskiem", 4)
    pg.fill("#plateInput", "KR 99999"); pg.press("#plateInput", "Enter"); f.wait(400)
    f.say("Czerwony komunikat: BRAK AWIZACJI – sygnał dźwiękowy. Zdjęcie pojazdu tylko po Twojej decyzji", 5)
    pg.locator("#onSiteBody").scroll_into_view_if_needed(); f.say("Lista pojazdów na terenie zakładu – z niej rejestrujesz wyjazd", 4)
    pg.click("#nav button[data-sec=awiz]"); f.wait(500)
    f.say("Awizacje: także z e-maili zatwierdzonych nadawców. Oznaczone „uzupełnij” wymagają poprawy", 5)
    pg.fill("#awCompany", "Serwis Wind"); pg.fill("#awPlates", "RSW 5555"); pg.fill("#awPersons", "Jan Serwisant; P-77")
    f.say("Nowa awizacja ręczna: firma, tablice, osoby z numerem przepustki, czas ważności", 5)
    pg.click("#formAwiz button[type=submit]"); f.wait(500)
    pg.click("#nav button[data-sec=fire]"); f.wait(500)
    f.say("Alarmy pożarowe: tylko rejestracja i powiadomienie Komendanta – program NIE steruje centralą SSP", 5)
    pg.fill("#fiLoc", "Hala A"); pg.fill("#fiZone", "Strefa 3"); pg.select_option("#fiType", "alarm_wstepny"); f.wait(600)
    pg.click("#formFire button[type=submit]"); f.wait(500)
    pg.click("#nav button[data-sec=book]"); f.wait(500)
    f.ctx.set_offline(True); f.wait(400)
    f.say("Brak internetu: czerwony pasek OFFLINE. Program działa dalej", 4)
    pg.fill("#bkBody", "Obchód bez uwag. Brama B zamknięta."); pg.click("#formBook button[type=submit]"); f.wait(400)
    f.say("Wpis do książki służby czeka w kolejce na tym komputerze", 4)
    f.ctx.set_offline(False); f.wait(900)
    f.say("Po powrocie sieci kolejka wysyła się sama – bez duplikatów", 4)
    pg.click("#nav button[data-sec=cmd]"); f.wait(500)
    f.say("Polecenia od Komendanta: potwierdź odbiór, potem przyjmij, rozpocznij i zgłoś wykonanie", 5)
    pg.click("button[data-to=odebrane]"); f.wait(500)
    pg.click("#nav button[data-sec=msg]"); f.wait(500)
    f.say("Łączność i SOS: wiadomości do Komendanta i patroli, przycisk SOS z potwierdzeniem", 5)
    f.say("RENGER Ochrona · SK NEXILIS POLAND · By CCTVG", 3)
    f.close()

def manager(br):
    f = Film(br, "07_RENGER_MANAGER_INSTRUKCJA", {"width": 1366, "height": 768}, {"loggedIn": True, "role": "komendant"}); pg = f.pg
    f.say("RENGER Manager – instrukcja dla kierownictwa i Komendanta (nagranie demonstracyjne, dane fikcyjne)", 5)
    f.say("Pulpit: pojazdy na terenie, awizacje dnia, alarmy, polecenia po terminie, patrole", 5)
    pg.click("#nav button[data-sec=patrols]"); f.wait(500)
    f.say("Patrole: wybierz dzień – widać trasy, odczytane i pominięte punkty NFC", 4)
    pg.click("#nav button[data-sec=gate]"); f.wait(500)
    f.say("Manager widzi bramę i pojazdy na terenie tak jak ochrona – do nadzoru", 4)
    pg.click("#nav button[data-sec=cmd]"); f.wait(500)
    f.say("Polecenia: wybierz szablon, odbiorcę (osobę lub całą rolę) i termin", 5)
    pg.select_option("#cmTemplate", "t1"); f.wait(500); pg.select_option("#cmTo", "role:patrol"); f.wait(600)
    pg.click("#formCmd button[type=submit]"); f.wait(500)
    f.say("Polecenie wysłane. Statusy: wysłane → odebrane → w trakcie → wykonane. Po terminie – alert", 5)
    pg.click("#nav button[data-sec=proc]"); f.wait(500)
    pg.fill("#prTitle", "Postępowanie przy alarmie pożarowym"); pg.fill("#prCat", "Bezpieczeństwo")
    f.say("Procedury: projekt nowej wersji (tekst lub PDF). Publikuje Super Administrator", 5)
    f.say("Pracownicy potwierdzają zapoznanie – widać, kto przeczytał, a kto nie", 4)
    pg.click("#nav button[data-sec=rep]"); f.wait(500)
    pg.select_option("#rpMod", "awizacje"); pg.click("#btnRep"); f.wait(600)
    f.say("Raporty: wybierz zakres i okres – statystyka i tabela", 4)
    f.say("Raport zapiszesz jako PDF do druku albo CSV do Excela", 4)
    pg.click("#nav button[data-sec=msg]"); f.wait(500)
    f.say("Łączność: wiadomości do ochrony i patroli, zgłoszenia SOS z potwierdzeniem", 4)
    f.say("RENGER Manager · SK NEXILIS POLAND · By CCTVG", 3)
    f.close()

# ---------- RENGER NFC Patrol: instrukcja ilustrowana ----------
STEPS = [
    ("Instalacja", "Zeskanuj kod QR od administratora i zainstaluj RENGER_ANDROID.apk", ["Kod QR", "Pobierz APK", "Zezwól na instalację"], "neutral"),
    ("Pierwsze uruchomienie", "Wpisz adres serwera i klucz publiczny – tylko raz", ["Adres serwera", "Klucz publiczny", "ZAPISZ"], "neutral"),
    ("Logowanie", "Własny e-mail i hasło, nazwa telefonu, czekasz na akceptację", ["E-mail", "Hasło", "Telefon 1", "ZALOGUJ"], "neutral"),
    ("Ekran główny", "Zielony pasek ONLINE i czas ostatniej synchronizacji", ["ONLINE · synchr. 06:02", "ROZPOCZNIJ SŁUŻBĘ"], "ok"),
    ("Rozpoczęcie służby", "Telefon pobiera trasy, punkty, awizacje i procedury – także do pracy offline", ["Służba od 06:00", "PATROL NFC", "KONTROLA POJAZDU", "ZGŁOSZENIE"], "ok"),
    ("Patrol NFC", "Wybierz trasę, przyłóż telefon do punktu – drgnięcie i zielony komunikat", ["Trasa: Obchód nocny", "Punkt 3 z 8 ✔", "████████░░░░"], "ok"),
    ("Pominięty punkt", "Kończąc z pominiętym punktem zobaczysz ostrzeżenie – Komendant dostanie powiadomienie", ["Pominięto: Brama B", "ZAKOŃCZ PATROL"], "warn"),
    ("Kontrola pojazdu", "Zdjęcie tablicy – numer odczytany w telefonie, bez internetu. Popraw, jeśli trzeba", ["KR 12345", "SPRAWDŹ AWIZACJĘ"], "neutral"),
    ("Pojazd awizowany", "Zielony komunikat – zapisz kontrolę", ["✔ POJAZD AWIZOWANY", "Firma Testowa", "ZAPISZ"], "ok"),
    ("Brak awizacji", "Czerwony komunikat, dźwięk i wibracja. Decyzja należy do ochrony", ["✖ BRAK AWIZACJI", "ZAPISZ BEZ ZDJĘCIA", "WYŚLIJ ZDJĘCIE?"], "bad"),
    ("Zgoda na zdjęcie", "Zdjęcie pojazdu wyślesz tylko po swojej decyzji i potwierdzeniu", ["Wysłać zdjęcie pojazdu?", "ANULUJ", "WYŚLIJ ZDJĘCIE"], "warn"),
    ("Zgłoszenie", "Kategoria, priorytet, miejsce, opis, zdjęcie. Alarm pożarowy tylko rejestruje", ["Kategoria: Usterka", "Miejsce: Hala A", "Opis…", "WYŚLIJ"], "neutral"),
    ("Polecenia i procedury", "Potwierdź odbiór polecenia; procedury czytasz offline i potwierdzasz", ["Sprawdź oświetlenie", "ODEBRANO", "Procedury (3)"], "neutral"),
    ("SOS", "Przycisk SOS i potwierdzenie. Bez internetu – zadzwoń do ochrony", ["SOS", "Potwierdź wysłanie"], "bad"),
    ("Praca offline", "Bez sieci pasek jest czerwony, wpisy czekają w kolejce i wyślą się same", ["OFFLINE · w kolejce: 3", "ZAKOŃCZ SŁUŻBĘ"], "bad"),
]
def phone_html(i):
    title, text, rows, tone = STEPS[i]
    offline = any(r.startswith("OFFLINE") for r in rows)
    bartxt = "OFFLINE" if offline else "ONLINE"
    bar = "#ff4d4f" if offline else "#2fbf71"                                   # pasek stanu połączenia
    tc = {"ok": "#2fbf71", "bad": "#ff4d4f", "warn": "#f2b233", "neutral": "#2fbf71"}[tone]  # kolor komunikatu
    items = "".join(f'<div class="it {"big" if r.isupper() and not r.startswith("OFFLINE") else ""} {"hl" if r.startswith(("✔","✖","SOS")) else ""}">{html.escape(r)}</div>' for r in rows)
    dots = "".join(f'<i class="{"on" if j == i else ""}"></i>' for j in range(len(STEPS)))
    return f"""<!DOCTYPE html><html lang="pl"><head><meta charset="utf-8"><style>
body{{margin:0;height:100vh;display:flex;align-items:center;justify-content:center;gap:70px;font-family:Segoe UI,Arial,sans-serif;color:#e9edf2;
 background:radial-gradient(900px 400px at 80% -10%,#2a1610 0,transparent 60%),#0d0f12}}
.ph{{width:300px;height:600px;border-radius:40px;border:10px solid #2a313b;background:#11141a;overflow:hidden;display:flex;flex-direction:column}}
.top{{background:#161a20;padding:14px 16px;border-bottom:2px solid #ff5a1f}}.top small{{color:#ff5a1f;letter-spacing:.2em;font-size:10px;font-weight:800}}
.top b{{display:block;font-size:15px}}.bar{{background:{bar};color:#08120c;font-weight:800;font-size:12px;padding:6px 16px}}
.sc{{padding:16px;display:flex;flex-direction:column;gap:12px}}.it{{background:#1d222a;border:1px solid #2a313b;border-radius:12px;padding:12px;font-size:14px}}
.it.big{{background:#ff5a1f;color:#fff;font-weight:800;text-align:center;border:0}}.it.hl{{font-weight:800;font-size:16px;text-align:center;background:{tc}33;border-color:{tc}}}
.tx{{max-width:560px}}.tx .c{{color:#ff5a1f;font-weight:800;letter-spacing:.22em;font-size:13px}}.tx h1{{font-size:40px;margin:8px 0 14px}}
.tx p{{font-size:24px;line-height:1.4;color:#cfd6df}}.n{{color:#8d98a6;font-size:15px}}.dots i{{display:inline-block;width:10px;height:10px;border-radius:50%;background:#2a313b;margin-right:6px}}
.dots i.on{{background:#ff5a1f}}.lab{{position:fixed;top:14px;right:18px;font-size:13px;color:#f2b233;border:1px solid #f2b233;border-radius:8px;padding:5px 10px}}
</style></head><body><div class="lab">Instrukcja ilustrowana – schemat ekranu, nie nagranie aplikacji</div>
<div class="ph"><div class="top"><small>SK NEXILIS POLAND</small><b>RENGER NFC PATROL</b></div><div class="bar">{bartxt}</div><div class="sc">{items}</div></div>
<div class="tx"><div class="c">KROK {i+1} Z {len(STEPS)}</div><h1>{html.escape(title)}</h1><p>{html.escape(text)}</p><div class="dots">{dots}</div></div></body></html>"""

def nfc(br):
    f = Film(br, "08_RENGER_NFC_PATROL_INSTRUKCJA_ILUSTROWANA", {"width": 1366, "height": 768}, page=None, mock=False)
    tmp = OUT / "_nfc_html"; tmp.mkdir(exist_ok=True)
    intro = tmp / "intro.html"
    intro.write_text("""<!DOCTYPE html><html lang="pl"><head><meta charset="utf-8"></head><body style="margin:0;height:100vh;display:grid;place-items:center;background:#0d0f12;color:#e9edf2;font-family:Segoe UI,Arial">
<div style="text-align:center"><div style="color:#ff5a1f;font-weight:800;letter-spacing:.25em">SK NEXILIS POLAND</div><h1 style="font-size:46px;margin:10px 0">RENGER NFC Patrol</h1>
<div style="font-size:22px;color:#cfd6df">Instrukcja dla pracownika patrolu</div><div style="margin-top:26px;color:#f2b233;font-size:17px">Instrukcja ilustrowana: schematy ekranów.<br>Wygląd aplikacji może się różnić – nagranie z telefonu po zbudowaniu APK.</div></div></body></html>""", encoding="utf-8")
    f.pg.goto(intro.as_uri()); f.say("RENGER NFC Patrol – instrukcja ilustrowana dla pracownika patrolu", 5)
    for i, (title, text, _, _) in enumerate(STEPS):
        p = tmp / f"s{i}.html"; p.write_text(phone_html(i), encoding="utf-8")
        f.pg.goto(p.as_uri()); f.say(text, 6)
    f.pg.goto(intro.as_uri()); f.say("RENGER NFC Patrol · SK NEXILIS POLAND · By CCTVG", 3)
    f.close(); shutil.rmtree(tmp)

if __name__ == "__main__":
  OUT.mkdir(parents=True, exist_ok=True)
  with sync_playwright() as p:
      exe = shutil.which("google-chrome")
      br = p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
      which = sys.argv[2:] or ["ochrona", "manager", "nfc"]
      if "ochrona" in which: ochrona(br)
      if "manager" in which: manager(br)
      if "nfc" in which: nfc(br)
      br.close()
