"""Pełny film instruktażowy zestawu RENGER RC 1.3: plansze rozdziałów + instalacja z pendrive'a (instrukcja ilustrowana)
+ filmy 05–08 (Server Configuration, Ochrona, Manager, NFC Patrol) w jednym pliku z napisami i rozdziałami.
Użycie: python3 -I zloz_film_zestawu.py <katalog_z_filmami>   (wymaga wcześniejszego nagraj_rc13.py i nagraj_filmy_aplikacji.py)"""
import sys, pathlib, subprocess, shutil, html, re
from playwright.sync_api import sync_playwright
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import nagraj_filmy_aplikacji as N  # noqa: E402  (klasa Film, nagrania z napisami)

D = pathlib.Path(sys.argv[1]); N.OUT = D
CSS = """body{margin:0;height:100vh;display:grid;place-items:center;font-family:Segoe UI,Arial,sans-serif;color:#e9edf2;
background:radial-gradient(900px 420px at 80% -10%,#2a1610 0,transparent 60%),#0d0f12}.c{color:#ff5a1f;font-weight:800;letter-spacing:.25em}
h1{font-size:50px;margin:12px 0}.p{font-size:23px;color:#cfd6df;max-width:900px;line-height:1.45}.v{color:#8d98a6;margin-top:22px;font-size:16px}
.box{display:flex;gap:28px;align-items:flex-start;max-width:1180px}.win{width:520px;border:1px solid #2a313b;border-radius:10px;background:#f3f3f3;color:#222;font-size:15px;overflow:hidden}
.win .t{background:#fff;border-bottom:1px solid #ddd;padding:8px 12px;font-weight:600}.win .b{padding:14px 16px}.win .r{padding:6px 0;display:flex;gap:8px;align-items:center}
.btn{display:inline-block;background:#e1e1e1;border:1px solid #adadad;padding:5px 14px;margin:3px;font-size:14px}.btn.h{outline:2px solid #ff5a1f;background:#ffe6dc}
.tx{max-width:560px}.tx h2{font-size:36px;margin:6px 0 12px}.tx p{font-size:22px;color:#cfd6df;line-height:1.4}.lab{position:fixed;top:14px;right:18px;font-size:13px;color:#f2b233;border:1px solid #f2b233;border-radius:8px;padding:5px 10px}"""

def card(title, sub, note=""):
    return f"<!DOCTYPE html><html lang='pl'><head><meta charset='utf-8'><style>{CSS}</style></head><body><div style='text-align:center'><div class='c'>SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE</div><h1>{html.escape(title)}</h1><div class='p'>{html.escape(sub)}</div><div class='v'>{html.escape(note)}</div></div></body></html>"

def win(title, rows, step, head, text):
    body = "".join(f"<div class='r'>{r}</div>" for r in rows)
    return (f"<!DOCTYPE html><html lang='pl'><head><meta charset='utf-8'><style>{CSS}</style></head><body><div class='lab'>Instrukcja ilustrowana – schemat okna</div>"
            f"<div class='box'><div class='win'><div class='t'>{html.escape(title)}</div><div class='b'>{body}</div></div>"
            f"<div class='tx'><div class='c'>{html.escape(step)}</div><h2>{html.escape(head)}</h2><p>{html.escape(text)}</p></div></div></body></html>")

B = lambda t, h=False: f"<span class='btn {'h' if h else ''}'>{html.escape(t)}</span>"
CK = lambda t, on=True: f"<span>{'☑' if on else '☐'}</span><span>{html.escape(t)}</span>"
INSTALL = [
    ("Pendrive", ["E:\\RENGER_SK_NEXILIS_USB_RC_1.3_ENTERPRISE", "📄 START_RENGER.exe", "📁 01_WINDOWS … 10_BACKUP", "📄 SHA256SUMS.txt"],
     "Krok 1", "Uruchom START_RENGER.exe", "Otwórz folder paczki na pendrivie i uruchom START_RENGER.exe. Przy ostrzeżeniu Windows: Więcej informacji → Uruchom mimo to (podpis testowy)."),
    ("START_RENGER – kreator", [B("1. Instalacja RENGER Manager"), B("2. Instalacja RENGER Ochrona"), B("3. Instalacja Administrator Studio"), B("4. RENGER NFC Patrol (Android)"),
      B("…"), B("Sprawdź sumy SHA-256 nośnika", True)], "Krok 2", "Sprawdź nośnik", "Najpierw: Sprawdź sumy SHA-256 nośnika. Wszystkie pliki muszą być zgodne."),
    ("START_RENGER – kreator", [B("1. Instalacja RENGER Manager", True), B("2. Instalacja RENGER Ochrona"), B("3. Instalacja Administrator Studio"), B("8. Konfiguracja magazynów plików")],
     "Krok 3", "Programy Windows", "Kroki 1–3 i 8 otwierają jeden instalator RENGER – kreator sam wybiera wersję 64- albo 32-bitową."),
    ("RENGER SECURITY ENTERPRISE – instalacja", [CK("RENGER Manager – kierownictwo"), CK("RENGER Ochrona – stanowisko przy bramie"), CK("RENGER Administrator Studio", False), CK("RENGER Server Configuration", False),
      B("Zainstaluj", True)], "Krok 4", "Zaznacz programy", "Zaznacz programy dla tego komputera. Studio i Server Configuration – tylko u Super Administratorów."),
    ("RENGER MANAGER – pierwsze uruchomienie", ["Adres serwera: https://renger.sknexilis.local", "Klucz publiczny: sb_publishable_…", B("Zapisz i połącz", True)],
     "Krok 5", "Połączenie z serwerem", "Przy pierwszym uruchomieniu wpisz adres serwera i klucz PUBLICZNY od administratora – nigdy klucz serwisowy."),
    ("START_RENGER – kreator", [B("4. RENGER NFC Patrol (Android)", True), "📁 02_ANDROID", "📄 RENGER_ANDROID_ARM64.apk"],
     "Krok 6", "Telefony", "Krok 4 otwiera folder z aplikacją na telefon. Najwygodniej: Administrator Studio → Aplikacja Android → kod QR."),
    ("START_RENGER – kreator", [B("6. Instalacja lokalnego serwera"), B("9. Diagnostyka systemu", True), B("10. Dokumentacja i filmy"), B("11. Kopie zapasowe i przywracanie")],
     "Krok 7", "Serwer, diagnostyka, dokumentacja", "Serwer własny instaluje informatyk (folder 03_SERVER). Diagnostyka sprawdza połączenie i certyfikat; raport trafia na pulpit."),
]

def segment(br, name, pages, intro=None):
    f = N.Film(br, name, {"width": 1366, "height": 768}, page=None, mock=False)
    tmp = D / f"_{name}_html"; tmp.mkdir(exist_ok=True)
    for i, (h, caption, secs) in enumerate(pages):
        p = tmp / f"{i}.html"; p.write_text(h, encoding="utf-8"); f.pg.goto(p.as_uri()); f.say(caption, secs)
    f.close(); shutil.rmtree(tmp)

def dur(p):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(p)], capture_output=True, text=True, check=True).stdout)

with sync_playwright() as p:
    exe = shutil.which("google-chrome")
    br = p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
    segment(br, "_z00_intro", [(card("Pełna instrukcja zestawu", "Instalacja z pendrive'a · Server Configuration · RENGER Ochrona · RENGER Manager · RENGER NFC Patrol",
        "RC 1.3 Enterprise Multi-Server Edition · By CCTVG · dane w nagraniach są fikcyjne"), "RENGER SECURITY ENTERPRISE – pełna instrukcja zestawu", 6)])
    segment(br, "_z01_instalacja", [(card("Rozdział 1", "Instalacja z pendrive'a"), "Rozdział 1: instalacja z pendrive'a", 3)] +
            [(win(t, rows, st, h, tx), tx, 6) for (t, rows, st, h, tx) in INSTALL])
    chapters = [("_z02", "Rozdział 2", "Server Configuration – serwer i magazyny danych (Administrator Studio)"),
                ("_z03", "Rozdział 3", "RENGER Ochrona – stanowisko przy bramie"),
                ("_z04", "Rozdział 4", "RENGER Manager – kierownictwo i Komendant"),
                ("_z05", "Rozdział 5", "RENGER NFC Patrol – telefon pracownika patrolu")]
    for key, t, s in chapters:
        segment(br, key, [(card(t, s), f"{t}: {s}", 3)])
    segment(br, "_z99_koniec", [(card("Dziękujemy", "Dokumentacja PDF: 05_DOKUMENTACJA · pomoc: administrator systemu SK Nexilis", "By CCTVG"), "RENGER SECURITY ENTERPRISE · SK NEXILIS POLAND · By CCTVG", 4)])
    br.close()

ORDER = ["_z00_intro", "_z01_instalacja", "_z02", "05_RENGER_SERVER_CONFIGURATION_DEMO", "_z03", "06_RENGER_OCHRONA_INSTRUKCJA",
         "_z04", "07_RENGER_MANAGER_INSTRUKCJA", "_z05", "08_RENGER_NFC_PATROL_INSTRUKCJA_ILUSTROWANA", "_z99_koniec"]
NAME = "00_RENGER_ZESTAW_PELNA_INSTRUKCJA"
# napisy: przesunięcie każdego fragmentu o długość poprzednich
def parse(srt):
    for blk in re.split(r"\n\s*\n", srt.strip()):
        ln = blk.splitlines()
        if len(ln) >= 3:
            a, b = [sum(float(x) * m for x, m in zip(re.split(r"[:,]", t.strip())[:3], (3600, 60, 1))) + int(t.strip()[-3:]) / 1000 for t in ln[1].split("-->")]
            yield a, b, " ".join(ln[2:])
subs, off, lst = [], 0.0, D / "_lista.txt"
lst.write_text("".join(f"file '{(D / (n + '.mp4')).as_posix()}'\n" for n in ORDER), encoding="utf-8")
for n in ORDER:
    for a, b, t in parse((D / f"{n}.srt").read_text(encoding="utf-8")): subs.append((a + off, b + off, t))
    off += dur(D / f"{n}.mp4")
(D / f"{NAME}.srt").write_text("\n".join(f"{i}\n{N.srt_time(a)} --> {N.srt_time(b)}\n{t}\n" for i, (a, b, t) in enumerate(subs, 1)), encoding="utf-8")
(D / f"{NAME}_LEKTOR.txt").write_text("\n".join(t for _, _, t in subs) + "\n", encoding="utf-8")
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", str(lst), "-vf", "scale=1366:768,fps=25",
                "-c:v", "libx264", "-preset", "veryfast", "-crf", "23", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(D / f"{NAME}.mp4")], check=True)
for n in ORDER:
    if n.startswith("_z"):
        for ext in (".mp4", ".srt", "_LEKTOR.txt"): (D / f"{n}{ext}").unlink(missing_ok=True)
lst.unlink()
print(f"Film: {NAME}.mp4 {dur(D / f'{NAME}.mp4'):.0f} s, napisy: {len(subs)}")
