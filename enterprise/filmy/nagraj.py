"""Nagrywanie filmów instruktażowych RENGER (Playwright → MP4 Full HD, polskie napisy wbudowane + .srt + tekst lektora).
Nagrywa RZECZYWISTE aplikacje (Administrator Studio, RENGER Operacje). Backend: serwer testowy (atrapa) z danymi fikcyjnymi –
informacja o tym jest na czołówce każdego filmu. Po wdrożeniu u SK Nexilis te same skrypty można uruchomić na prawdziwym projekcie.
Uruchom: python3 -I nagraj.py <ochrona|manager|studio> <katalog_wyjściowy>"""
import json, pathlib, subprocess, sys, time
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parents[1] / "manager-online"
W, H = 1920, 1080
OVERLAY_JS = """
(() => { if (document.getElementById('__cap')) return;
  const s = document.createElement('style'); s.textContent = `
  #__cap{position:fixed;left:50%;bottom:34px;transform:translateX(-50%);max-width:1500px;background:rgba(0,0,0,.82);color:#fff;font:600 30px/1.35 'Segoe UI',Arial;
    padding:14px 26px;border-radius:12px;border-left:6px solid #ff5a1f;z-index:99999;text-align:center;display:none;box-shadow:0 8px 30px #000a}
  #__card{position:fixed;inset:0;z-index:99998;display:none;place-items:center;text-align:center;background:radial-gradient(1200px 600px at 70% 10%,#3a170c,#0d0f12 70%);color:#fff;font-family:'Segoe UI',Arial}
  #__card .c{color:#ff5a1f;font-weight:800;letter-spacing:.3em;font-size:34px}#__card h1{font-size:72px;margin:18px 0 10px}#__card .s{font-size:30px;color:#cfd6df;letter-spacing:.12em}
  #__card .n{margin-top:40px;font-size:22px;color:#f2b233;max-width:1300px}#__card .v{margin-top:16px;color:#8d98a6;font-size:24px}
  .__hl{outline:5px solid #ff5a1f!important;outline-offset:4px;border-radius:8px;transition:outline .2s}`;
  document.head.appendChild(s);
  const c = document.createElement('div'); c.id='__cap'; document.body.appendChild(c);
  const k = document.createElement('div'); k.id='__card'; document.body.appendChild(k);
})()"""

class Film:
    def __init__(self, page, name):
        self.p, self.name, self.t0, self.subs = page, name, time.time(), []
    def _ov(self): self.p.evaluate(OVERLAY_JS)
    def now(self): return time.time() - self.t0
    def cap(self, text, secs=4.0):
        self._ov(); start = self.now()
        self.p.evaluate("t => { const c=document.getElementById('__cap'); c.textContent=t; c.style.display='block'; }", text)
        self.p.wait_for_timeout(int(secs * 1000))
        self.subs.append((start, self.now(), text))
    def hide(self): self.p.evaluate("() => { const c=document.getElementById('__cap'); if(c) c.style.display='none'; }")
    def card(self, title, sub, note="", secs=5.0, outro=False):
        self._ov(); start = self.now()
        html = (f"<div><div class='c'>SK NEXILIS POLAND</div><h1>{title}</h1><div class='s'>{sub}</div>"
                + (f"<div class='n'>{note}</div>" if note else "") + f"<div class='v'>{'By CCTVG' if outro else 'RENGER SECURITY ENTERPRISE · By CCTVG'}</div></div>")
        self.p.evaluate("h => { const k=document.getElementById('__card'); k.innerHTML=h; k.style.display='grid'; }", html)
        self.p.wait_for_timeout(int(secs * 1000))
        self.p.evaluate("() => document.getElementById('__card').style.display='none'")
        self.subs.append((start, self.now(), f"{title} – {sub}" + (f". {note}" if note else "")))
    def hl(self, sel, on=True):
        self.p.evaluate("([s,o]) => { const e=document.querySelector(s); if(e) e.classList.toggle('__hl', o); }", [sel, on])
    def click(self, sel, text=None, secs=3.5):
        self.hl(sel)
        if text: self.cap(text, secs)
        self.p.click(sel); self.hl(sel, False); self.p.wait_for_timeout(600)
    def type(self, sel, value, delay=60):
        self.hl(sel); self.p.click(sel); self.p.fill(sel, ""); self.p.type(sel, value, delay=delay); self.hl(sel, False)

def srt(subs, path):
    f = lambda t: f"{int(t//3600):02}:{int(t%3600//60):02}:{int(t%60):02},{int((t%1)*1000):03}"
    path.write_text("\n".join(f"{i}\n{f(a)} --> {f(b)}\n{t}\n" for i, (a, b, t) in enumerate(subs, 1)), encoding="utf-8")

def open_app(br, app, init, mock, tmp):
    ctx = br.new_context(viewport={"width": W, "height": H}, record_video_dir=str(tmp), record_video_size={"width": W, "height": H})
    pg = ctx.new_page()
    pg.route("**/supabase-js@2", lambda r: r.fulfill(body=mock, content_type="application/javascript"))
    pg.route("**/config.js", lambda r: r.fulfill(body="window.RENGER_CONFIG={supabaseUrl:'https://demo.supabase.co',supabasePublishableKey:'sb_publishable_demo'};", content_type="application/javascript"))
    pg.add_init_script("window.__mockInit=" + json.dumps(init) + "; document.addEventListener('DOMContentLoaded',()=>{document.body.style.zoom='1.2'});")
    pg.goto((ROOT / app / "index.html").as_uri()); pg.wait_for_timeout(800)
    return ctx, pg

NOTE = "Nagranie demonstracyjne: rzeczywista aplikacja, dane fikcyjne, serwer testowy. Nie jest to nagranie z wdrożenia w zakładzie."

def scen_ochrona(f, pg):
    f.card("RENGER OCHRONA", "Instrukcja dla pracownika ochrony", NOTE, 7)
    f.cap("Uruchom program RENGER OCHRONA ze skrótu na pulpicie. Zaloguj się służbowym e-mailem i hasłem.", 5)
    f.type("#loginEmail", "jan.ochrona@sknexilis.test"); f.type("#loginPass", "Haslo-Testowe-123", 30)
    f.click("#formLogin button[type=submit]", "Kliknij Zaloguj. Każdy pracownik ma własne konto – nie używamy wspólnych haseł.", 4)
    pg.wait_for_timeout(800)
    f.cap("Na górze widzisz stan połączenia i czas ostatniej synchronizacji. Pulpit pokazuje awizacje, pojazdy na terenie, alarmy i SOS.", 6)
    f.hl("#conn"); f.cap("Zielony znacznik ONLINE oznacza połączenie z serwerem. Bez internetu pojawi się OFFLINE i licznik wpisów w kolejce.", 6); f.hl("#conn", False)
    f.click("#nav button[data-sec=awiz]", "Zakładka Awizacje. Awizacje z e-maili od zatwierdzonych nadawców pojawiają się same, z sygnałem dźwiękowym.", 6)
    f.cap("Awizacja oznaczona „uzupełnij” ma braki – np. bez daty. Kliknij Edytuj i uzupełnij dane ręcznie.", 6)
    f.click("button[data-aedit]", "Edycja awizacji: sprawdź firmę, osoby, tablice i daty, potem zapisz.", 5)
    f.click("#btnAwizCancel", None)
    f.cap("Nową awizację wpiszesz ręcznie w formularzu poniżej: rodzaj, firma, tablice, osoby z numerem przepustki i daty ważności.", 6)
    f.type("#awCompany", "Serwis Wind Sp. z o.o."); f.type("#awPlates", "RSW 5555"); f.type("#awPersons", "Jan Serwisant; P-77", 40)
    f.click("#formAwiz button[type=submit]", "Zapisz awizację. Program sam ujednolica zapis tablic – wielkie litery, bez spacji.", 5)
    f.click("#nav button[data-sec=gate]", "Zakładka Brama: kontrola tablicy przy wjeździe.", 4)
    f.type("#plateInput", "ab 123 cd", 120)
    f.click("#btnCheckPlate", "Wpisz numer i kliknij Sprawdź. Zielony komunikat – pojazd ma ważną awizację.", 6)
    f.click("button[data-dec=wpuszczono]", "Decyzja o wjeździe należy do Ciebie. Kliknij Wjazd – wpuszczono. Wpis trafia do ewidencji ruchu.", 6)
    f.type("#plateInput", "KR 99999", 120)
    f.click("#btnCheckPlate", "Pojazd bez awizacji: czerwony komunikat i sygnał dźwiękowy. Postępuj zgodnie z procedurą – możesz odmówić wjazdu.", 7)
    f.cap("Lista „Pojazdy na terenie” pokazuje, kto wjechał i jeszcze nie wyjechał. Przycisk Wyjazd rejestruje wyjazd.", 6)
    f.click("#nav button[data-sec=fire]", "Alarmy pożarowe. RENGER tylko rejestruje alarm i powiadamia Adama i Komendanta – nie steruje centralą SSP.", 7)
    f.type("#fiLoc", "Hala A"); f.type("#fiZone", "Strefa 3 / czujka 12"); pg.select_option("#fiType", "alarm_wstepny")
    f.type("#fiDesc", "Zadziałanie czujki, sprawdzono strefę.", 40)
    f.click("#formFire button[type=submit]", "Wpisz miejsce, czujkę lub strefę, rodzaj i opis, potem Zarejestruj alarm.", 5)
    f.cap("Przycisk „Działania / zamknij” pozwala wpisać podjęte działania, powiadomienie służb i zakończyć alarm. Przycisk PDF tworzy raport.", 7)
    f.click("#nav button[data-sec=book]", "Elektroniczna książka służby: zdarzenia, usterki, osoby, przekazanie zmiany.", 5)
    f.type("#bkBody", "Obchód zewnętrzny bez uwag. Brama 2 zamknięta.", 40)
    f.click("#formBook button[type=submit]", "Dodaj wpis. Niżej ewidencja kluczy: wydanie i zwrot.", 5)
    f.click("#nav button[data-sec=cmd]", "Polecenia od Adama i Komendanta. Potwierdź odbiór, potem przyjęcie, rozpoczęcie i wykonanie.", 6)
    f.click("button[data-to=odebrane]", "Kliknij „Potwierdź odbiór” – zlecający widzi to od razu.", 5)
    f.click("#nav button[data-sec=proc]", "Procedury: przeczytaj obowiązującą wersję i kliknij „Zapoznałem się”.", 5)
    f.click("#nav button[data-sec=msg]", "Łączność: wiadomości z patrolami i kierownictwem oraz lista SOS z przyciskiem potwierdzenia.", 6)
    f.cap("Praca bez internetu: wpisy zapisują się na komputerze i wysyłają automatycznie po odzyskaniu połączenia. Nowe e-maile z awizacjami dotrą dopiero po połączeniu.", 8)
    f.cap("Koniec zmiany: dodaj wpis „przekazanie zmiany” w książce służby, wydrukuj raport zmiany i wyloguj się.", 6)
    f.hide(); f.card("RENGER OCHRONA", "Dziękujemy", "", 4, outro=True)

def scen_manager(f, pg):
    f.card("RENGER MANAGER", "Zarządzanie – Adam i Komendant", NOTE, 7)
    f.cap("RENGER Manager działa na laptopie (program Windows) i na telefonie (przeglądarka). Komendant ma nadzór operacyjny bez dostępu do konfiguracji serwera.", 8)
    f.cap("Pulpit: awizacje, pojazdy na terenie, alarmy, SOS, patrole i polecenia w jednym miejscu.", 6)
    f.click("#nav button[data-sec=patrols]", "Patrole: kto, kiedy, jaką trasą, ile odczytów i które punkty pominięto.", 6)
    f.click("#nav button[data-sec=awiz]", "Awizacje: podgląd wszystkich awizacji, filtr dzienny, oczekujące, na terenie i do uzupełnienia.", 6)
    f.click("#nav button[data-sec=fire]", "Alarmy pożarowe: historia, status, działania i raport PDF.", 5)
    f.click("#nav button[data-sec=cmd]", "Polecenia: wybierz szablon, odbiorcę – całą zmianę lub osobę – priorytet i termin.", 6)
    pg.select_option("#cmTemplate", "t1"); pg.select_option("#cmTo", "role:patrol")
    f.cap("Szablon wypełnia tytuł, treść i termin. Odbiorca: Patrol NFC (wszyscy).", 5)
    f.click("#formCmd button[type=submit]", "Wyślij polecenie. Odbiorca dostaje powiadomienie na telefonie.", 5)
    f.cap("Statusy: wysłane, odebrane, przyjęte, w realizacji, wykonane, przeterminowane. Po terminie system sam oznacza polecenie i powiadamia zlecającego.", 8)
    f.click("button[data-chist]", None)
    pg.wait_for_timeout(300)
    f.click("#nav button[data-sec=proc]", "Procedury: Komendant przygotowuje projekt z PDF, Adam zatwierdza i publikuje. Pracownicy potwierdzają zapoznanie.", 7)
    f.click("#nav button[data-sec=rep]", "Raporty: wybierz zakres i okres. Statystyki, eksport PDF i CSV do Excela.", 6)
    pg.select_option("#rpMod", "awizacje"); f.click("#btnRep", "Przykład: raport awizacji z podziałem na statusy.", 6)
    f.click("#nav button[data-sec=msg]", "Łączność z ochroną i patrolami oraz obsługa SOS.", 5)
    f.cap("Różnice uprawnień: Adam i drugi Super Administrator mają pełny nadzór i Administrator Studio. Komendant: patrole, polecenia, awizacje, alarmy, raporty i projekty procedur.", 9)
    f.hide(); f.card("RENGER MANAGER", "Dziękujemy", "", 4, outro=True)

def scen_studio(f, pg):
    f.card("ADMINISTRATOR STUDIO", "Wyłącznie dla uprawnionych administratorów", NOTE, 7)
    f.cap("Administrator Studio otwierasz programem KONFIGURATOR SERWERA albo w przeglądarce. Logowanie wymaga hasła i kodu 2FA.", 7)
    f.type("#loginEmail", "adam.test@sknexilis.test"); f.type("#loginPass", "Haslo-Testowe-123", 30)
    f.click("#formLogin button[type=submit]", "Po haśle program prosi o kod z aplikacji uwierzytelniającej na Twoim telefonie.", 5)
    f.type("#mfaCode", "123456", 150)
    f.click("#formMfa button[type=submit]", "Wpisz 6 cyfr i potwierdź.", 4)
    pg.wait_for_timeout(600)
    f.cap("Ekran powitalny: SK NEXILIS POLAND – Witaj, Adam! – RENGER ADMINISTRATOR STUDIO.", 6)
    f.cap("Zalecane są dwa niezależne konta Super Administratora. Ostatniego aktywnego Super Administratora nie da się usunąć ani zablokować.", 7)
    f.click("#nav button[data-sec=invites]", "Zaproszenia: konta zakłada się tylko przez zaproszenie na zweryfikowany adres służbowy.", 6)
    f.type("#invEmail", "drugi.admin@sknexilis.test"); f.type("#invName", "Drugi Administrator"); pg.select_option("#invRole", "super_admin")
    f.cap("Rola wynika tylko z wyboru w formularzu – nigdy z imienia czy nazwiska.", 5)
    f.click("#formInvite button[type=submit]", "Wyślij zaproszenie. Osoba ustawi hasło i 2FA przy pierwszym logowaniu.", 5)
    f.click("#nav button[data-sec=users]", "Użytkownicy i role: zmiana roli, blokada, wylogowanie ze wszystkich urządzeń, reset 2FA.", 6)
    f.click("button[data-act=role][data-id='u-pat']", "Zmiana roli to operacja krytyczna: przepisz e-mail osoby i podaj aktualny kod 2FA.", 7)
    f.click("#btnCritCancel", None)
    f.click("#nav button[data-sec=devices]", "Urządzenia: akceptacja telefonów, maksymalnie dwa aktywne. Zgubiony telefon oznacz jako Zgubiony.", 7)
    f.click("#nav button[data-sec=mail]", "Poczta i nadawcy: domeny służbowe, zatwierdzeni nadawcy awizacji, test połączenia i rejestr odebranych wiadomości.", 7)
    f.click("#nav button[data-sec=android]", "Aplikacja Android: wgraj APK, a program utworzy czasowy link i kod QR do bezpiecznego pobrania.", 6)
    f.click("#nav button[data-sec=config]", "Konfiguracja modułów z historią zmian. Hasła i klucze nigdy nie trafiają do konfiguracji.", 6)
    f.click("#nav button[data-sec=builder]", "Kreator: kategorie zdarzeń, formularze, szablony poleceń i raportów, punkty NFC, trasy i harmonogram obchodów.", 7)
    f.click("#nav button[data-sec=backup]", "Kopie zapasowe: kopia danych z sumą SHA-256, eksport i przywracanie konfiguracji (z kodem 2FA).", 7)
    f.click("#nav button[data-sec=diag]", "Diagnostyka: baza, schemat, Realtime, funkcje serwera, kopie, urządzenia, alarmy i polecenia.", 7)
    f.click("#nav button[data-sec=audit]", "Audyt: każda zmiana uprawnień i konfiguracji. Wpisów nie da się zmienić ani usunąć.", 6)
    f.click("#nav button[data-sec=security]", "Moje 2FA: dodaj zapasowy czynnik. Jeśli zgubisz telefon, reset 2FA wykona drugi Super Administrator.", 7)
    f.hide(); f.card("ADMINISTRATOR STUDIO", "Dziękujemy", "", 4, outro=True)

FILMS = {
    "ochrona": ("operacje", "mock_operacje.js", {"role": "ochrona"}, scen_ochrona, "02_RENGER_OCHRONA_INSTRUKCJA"),
    "manager": ("operacje", "mock_operacje.js", {"role": "komendant", "loggedIn": True}, scen_manager, "03_RENGER_MANAGER_ZARZADZANIE"),
    "studio": ("admin-studio", "mock_supabase.js", {}, scen_studio, "04_ADMINISTRATOR_STUDIO_SK_NEXILIS"),
}

if __name__ == "__main__":
    key, out = sys.argv[1], pathlib.Path(sys.argv[2]); out.mkdir(parents=True, exist_ok=True)
    app, mockf, init, scen, name = FILMS[key]
    tmp = out / ("_tmp_" + key); tmp.mkdir(exist_ok=True)
    mock = (ROOT / "tests" / mockf).read_text(encoding="utf-8")
    with sync_playwright() as p:
        br = p.chromium.launch()
        ctx, pg = open_app(br, app, init, mock, tmp)
        pg.on("dialog", lambda d: d.dismiss())
        pg.on("popup", lambda w: w.close())
        f = Film(pg, name); f.t0 = time.time()
        scen(f, pg)
        video = pg.video.path(); ctx.close(); br.close()
    srt(f.subs, out / f"{name}.srt")
    (out / f"{name}_LEKTOR.txt").write_text("\n\n".join(t for _, _, t in f.subs), encoding="utf-8")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(video), "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo", "-i", str(out / f"{name}.srt"),
                    "-map", "0:v", "-map", "1:a", "-map", "2:s", "-shortest", "-c:v", "libx264", "-preset", "veryfast", "-crf", "22", "-pix_fmt", "yuv420p",
                    "-r", "25", "-vf", f"scale={W}:{H}", "-c:a", "aac", "-b:a", "64k", "-c:s", "mov_text", "-metadata:s:s:0", "language=pol",
                    "-metadata", f"title={name}", str(out / f"{name}.mp4")], check=True)
    import shutil; shutil.rmtree(tmp, ignore_errors=True)
    print(name, "gotowe")
