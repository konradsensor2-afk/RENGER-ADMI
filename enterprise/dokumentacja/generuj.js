// Generuje dokumentację RENGER (Word). PDF-y: LibreOffice (generuj.sh).
const fs = require("fs"), path = require("path");
const { Document, Packer, Paragraph, TextRun, HeadingLevel, Table, TableRow, TableCell, WidthType, ShadingType, LevelFormat, AlignmentType, Footer, PageNumber, BorderStyle } = require("docx");
const OUT = process.argv[2] || ".";
const ORANGE = "FF5A1F", W = 9638; // A4 z marginesami 1 cal → szerokość tekstu w DXA

const P = (t, o = {}) => new Paragraph({ spacing: { after: 120 }, ...o, children: [].concat(t).map(x => typeof x === "string" ? new TextRun(x) : x) });
const B = t => new Paragraph({ numbering: { reference: "kropki", level: 0 }, spacing: { after: 60 }, children: [new TextRun(t)] });
const N = t => new Paragraph({ numbering: { reference: "numery", level: 0 }, spacing: { after: 60 }, children: [new TextRun(t)] });
const H1 = t => new Paragraph({ heading: HeadingLevel.HEADING_1, children: [new TextRun(t)] });
const H2 = t => new Paragraph({ heading: HeadingLevel.HEADING_2, children: [new TextRun(t)] });
const WARN = t => new Paragraph({ spacing: { before: 120, after: 160 }, border: { left: { style: BorderStyle.SINGLE, size: 24, color: "F2B233", space: 8 } }, children: [new TextRun({ text: t, italics: true })] });
function T(head, rows, widths) {
  const cell = (t, h) => new TableCell({ width: { size: widths[0], type: WidthType.DXA }, shading: h ? { type: ShadingType.CLEAR, fill: "2A313B", color: "auto" } : undefined,
    margins: { top: 60, bottom: 60, left: 100, right: 100 }, children: [new Paragraph({ children: [new TextRun({ text: t, bold: h, color: h ? "FFFFFF" : undefined })] })] });
  const row = (r, h) => new TableRow({ tableHeader: h, children: r.map((t, i) => { const c = cell(t, h); c.options = c.options; return new TableCell({ ...c.options, width: { size: widths[i], type: WidthType.DXA },
    shading: h ? { type: ShadingType.CLEAR, fill: "2A313B", color: "auto" } : undefined, margins: { top: 60, bottom: 60, left: 100, right: 100 },
    children: [new Paragraph({ children: [new TextRun({ text: t, bold: h, color: h ? "FFFFFF" : undefined })] })] }); }) });
  return new Table({ width: { size: W, type: WidthType.DXA }, columnWidths: widths, rows: [row(head, true), ...rows.map(r => row(r, false))] });
}
function cover(title, sub, who) {
  return [
    new Paragraph({ spacing: { before: 2400, after: 120 }, alignment: AlignmentType.CENTER, children: [new TextRun({ text: "SK NEXILIS POLAND", bold: true, color: ORANGE, size: 32, characterSpacing: 120 })] }),
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 120 }, children: [new TextRun({ text: "RENGER SECURITY ENTERPRISE", bold: true, size: 40 })] }),
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 600 }, children: [new TextRun({ text: "By CCTVG", color: "666666", size: 24 })] }),
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 160 }, children: [new TextRun({ text: title, bold: true, size: 48 })] }),
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 160 }, children: [new TextRun({ text: sub, size: 28 })] }),
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 1200 }, children: [new TextRun({ text: who, size: 24, color: "666666" })] }),
    new Paragraph({ alignment: AlignmentType.CENTER, children: [new TextRun({ text: "Wersja 0.5 · 20.12.2026 · dane w przykładach są fikcyjne", size: 20, color: "666666" })] }),
    new Paragraph({ pageBreakBefore: true, children: [] }),
  ];
}
function doc(file, title, sub, who, body) {
  const d = new Document({
    creator: "CCTVG Konrad Szewc", title, description: sub,
    styles: { default: { document: { run: { font: "Arial", size: 22 } } },
      paragraphStyles: [
        { id: "Heading1", name: "Heading 1", basedOn: "Normal", next: "Normal", quickFormat: true, run: { font: "Arial", size: 32, bold: true, color: ORANGE }, paragraph: { spacing: { before: 360, after: 160 }, keepNext: true, outlineLevel: 0 } },
        { id: "Heading2", name: "Heading 2", basedOn: "Normal", next: "Normal", quickFormat: true, run: { font: "Arial", size: 26, bold: true }, paragraph: { spacing: { before: 240, after: 100 }, keepNext: true, outlineLevel: 1 } }] },
    numbering: { config: [
      { reference: "kropki", levels: [{ level: 0, format: LevelFormat.BULLET, text: "•", alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 720, hanging: 360 } } } }] },
      { reference: "numery", levels: [{ level: 0, format: LevelFormat.DECIMAL, text: "%1.", alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 720, hanging: 360 } } } }] }] },
    sections: [{ properties: { page: { margin: { top: 1134, bottom: 1134, left: 1134, right: 1134 } } },
      footers: { default: new Footer({ children: [new Paragraph({ alignment: AlignmentType.CENTER, children: [new TextRun({ text: "SK NEXILIS POLAND · RENGER · " + title + " · strona ", size: 16, color: "888888" }), new TextRun({ children: [PageNumber.CURRENT], size: 16, color: "888888" })] })] }) },
      children: [...cover(title, sub, who), ...body] }] });
  return Packer.toBuffer(d).then(b => fs.writeFileSync(path.join(OUT, file), b));
}

const STAN = [H1("Stan wdrożenia – co jest gotowe, a co wymaga działań"),
  T(["Element", "Stan na 20.12.2026"], [
    ["Administrator Studio, RENGER Operacje (Manager Online, Ochrona)", "Gotowe, przetestowane automatycznie. Wymaga projektu Supabase SK Nexilis."],
    ["Programy Windows 32-bit + START.exe", "Zbudowane, niepodpisane cyfrowo, nieuruchomione jeszcze na Windows w zakładzie."],
    ["Odbiór awizacji e-mail (IMAP)", "Gotowe i przetestowane na serwerze testowym. Wymaga skrzynki SK Nexilis. Microsoft 365 – nieobsługiwany."],
    ["RENGER NFC Patrol (Android) 4.0", "Kod gotowy, APK niezbudowany (GitHub Actions wstrzymany przez płatność konta)."],
    ["Kamery IP / ANPR stacjonarne, detekcja ruchu", "Po weryfikacji infrastruktury i testach sprzętu na miejscu."],
    ["Filmy MP4", "Nagrania demonstracyjne interfejsu (dane fikcyjne, serwer testowy), napisy PL, bez głosu lektora."]], [4200, 5438])];

const ADAM = [
  H1("Dla kogo jest ten dokument"), P("Przewodnik dla Adama Burdzego – Super Administratora systemu RENGER w SK Nexilis Poland. Opisuje pierwsze uruchomienie, codzienny nadzór, administrację i bezpieczeństwo."),
  ...STAN,
  H1("Składniki systemu"),
  T(["Program", "Kto używa", "Do czego"], [
    ["Administrator Studio (KONFIGURATOR SERWERA)", "Adam, drugi Super Administrator", "Konta, role, 2FA, urządzenia, poczta, konfiguracja, kreator, kopie, diagnostyka, audyt"],
    ["RENGER MANAGER (laptop i telefon)", "Adam, Komendant", "Patrole, awizacje, alarmy, polecenia, procedury, raporty, łączność"],
    ["RENGER OCHRONA", "Pracownicy ochrony", "Brama i tablice, awizacje, wjazd/wyjazd, książka służby, klucze, alarmy pożarowe"],
    ["RENGER NFC Patrol (Android)", "Patrole (2 telefony)", "Służba, obchody NFC, ANPR, zgłoszenia, polecenia, procedury, SOS"]], [3000, 2300, 4338]),
  H1("Pierwsze uruchomienie"),
  N("Właściciel konta Supabase SK Nexilis zakłada projekt i uruchamia migracje (instrukcja: WDROZENIE_SUPABASE.md)."),
  N("Właściciel projektu tworzy konto Adama i wykonuje jednorazowo funkcję sk_bootstrap_first_super_admin."),
  N("Zainstaluj KONFIGURATOR SERWERA z pendrive (START.exe), wpisz adres projektu i klucz publiczny."),
  N("Zaloguj się, zeskanuj kod 2FA aplikacją uwierzytelniającą na swoim telefonie."),
  N("Poczta i nadawcy: dodaj domenę służbową. Zaproszenia: zaproś drugiego Super Administratora wskazanego przez kierownictwo."),
  N("Zaproś Komendanta, pracowników ochrony i patroli. Każda osoba ma własne konto."),
  N("Kreator: punkty NFC (UID tagów), trasy, harmonogram obchodów, kategorie zdarzeń, szablony poleceń."),
  N("Aplikacja Android: wgraj APK, wydrukuj kod QR, zainstaluj na dwóch telefonach, zaakceptuj je w zakładce Urządzenia."),
  N("Poczta: skonfiguruj skrzynkę (KONFIGURACJA_POCZTY.md), zatwierdzonych nadawców, wykonaj Test połączenia."),
  N("Kopie: wykonaj pierwszą kopię danych i pobierz kopię konfiguracji."),
  H1("Bezpieczeństwo kont"),
  B("Dwa niezależne konta Super Administratora, bez wspólnych haseł. Rola nigdy nie wynika z imienia czy nazwiska."),
  B("Operacje krytyczne (zmiana roli, blokada, reset 2FA, zaproszenie Super Administratora, zgubione urządzenie, konfiguracja serwera i poczty) wymagają przepisania e-maila osoby i świeżego kodu 2FA."),
  B("Ostatniego aktywnego Super Administratora nie da się usunąć, zablokować ani odebrać mu roli."),
  B("Zgubiony telefon z 2FA: reset wykonuje drugi Super Administrator (Użytkownicy → Reset 2FA). Utrata obu: właściciel projektu Supabase usuwa czynnik w panelu Supabase."),
  B("Każda zmiana uprawnień i konfiguracji trafia do audytu, a obaj Super Administratorzy dostają powiadomienie."),
  B("„Wyloguj wszędzie” natychmiast unieważnia sesje osoby na wszystkich urządzeniach."),
  H1("Codzienny nadzór (RENGER Manager)"),
  B("Pulpit: awizacje oczekujące, pojazdy na terenie, alarmy, SOS, patrole niepełne, polecenia przeterminowane."),
  B("Polecenia: szablon, odbiorca (rola lub osoba), priorytet, termin. Statusy: wysłane → odebrane → przyjęte → w realizacji → wykonane; po terminie – przeterminowane."),
  B("Polecenia cykliczne ustawiasz w bazie (sk_command_recurring) – w następnej wersji z poziomu Studio."),
  B("Procedury: Komendant przygotowuje projekt (tekst lub PDF), Ty zatwierdzasz i publikujesz; pracownicy potwierdzają zapoznanie."),
  B("Raporty: patrole, awizacje, ruch pojazdów, alarmy, polecenia, incydenty, książka służby – PDF i CSV."),
  H1("Kopie zapasowe i odtwarzanie"),
  B("Administrator Studio → Kopie: kopia danych (JSON.gz z sumą SHA-256) w prywatnym magazynie projektu."),
  B("Eksport konfiguracji do pliku i przywracanie (słowo PRZYWRÓĆ + kod 2FA)."),
  B("Pełne odtworzenie bazy: kopie Supabase (codzienne / PITR) – zgodnie z planem hostingu SK Nexilis."),
  H1("Licencja i niezależność"),
  P("Licencja Enterprise Lifetime: bez obowiązkowych abonamentów CCTVG, bez zdalnej blokady, bez ukrytej telemetrii i bez ukrytego dostępu CCTVG. SK Nexilis otrzymuje kod źródłowy, narzędzia budowania i dokumentację. Koszty hostingu (Supabase, poczta, domena) ponosi SK Nexilis osobno."),
];

const OCHRONA = [
  H1("Logowanie i stan połączenia"),
  B("Uruchom RENGER OCHRONA ze skrótu. Zaloguj się własnym e-mailem i hasłem – nie używamy wspólnych kont."),
  B("Na górze: ONLINE/OFFLINE, liczba wpisów w kolejce i czas ostatniej synchronizacji."),
  H1("Awizacje"),
  B("Awizacje z e-maili zatwierdzonych nadawców pojawiają się same, z sygnałem dźwiękowym."),
  B("„Uzupełnij” – w e-mailu czegoś brakowało. Kliknij Edytuj, uzupełnij dane, zapisz."),
  B("Nową awizację wpisujesz ręcznie: rodzaj, firma, tablice, osoby (imię i nazwisko; nr przepustki), daty."),
  H1("Brama – kontrola tablic"),
  N("Wpisz numer rejestracyjny i kliknij Sprawdź."),
  N("Zielony komunikat: pojazd awizowany. Czerwony z sygnałem: brak awizacji – postępuj według procedury."),
  N("Decyzję podejmujesz Ty: Wjazd – wpuszczono, Odmowa wjazdu albo Wyjazd."),
  B("„Pojazdy na terenie” pokazuje pojazdy, które wjechały i nie wyjechały."),
  H1("Alarm pożarowy"),
  WARN("RENGER nie steruje centralą sygnalizacji pożaru. Reset i wyciszanie wykonuje się wyłącznie na centrali SSP, zgodnie z instrukcją zakładu."),
  N("Zarejestruj alarm: data i godzina, lokalizacja, czujka/strefa, rodzaj, opis."),
  N("„Działania / zamknij”: wpisz podjęte działania, zaznacz powiadomienie służb, zakończ alarm."),
  N("Przycisk PDF tworzy raport alarmu. Adam i Komendant dostają powiadomienia automatycznie."),
  H1("Książka służby i klucze"),
  B("Wpisy: zdarzenie, usterka, osoba, przekazanie zmiany, ewakuacja (lista pomocnicza), inne."),
  B("Klucze: wybierz klucz, wpisz osobę, Wydaj klucz. Zwrot – przycisk przy wydaniu. Klucza wydanego nie da się wydać drugi raz."),
  H1("Polecenia, procedury, łączność, SOS"),
  B("Polecenia: Potwierdź odbiór → Przyjmuję → Rozpoczynam → Wykonane (z uwagami)."),
  B("Procedury: przeczytaj i kliknij „Zapoznałem się”."),
  B("Łączność: wiadomości z patrolami i kierownictwem. SOS: potwierdź przyjęcie wezwania."),
  H1("Praca bez internetu"),
  P("Wpisy (ruch pojazdów, awizacje ręczne, alarmy, książka, klucze, wiadomości) zapisują się na komputerze i wysyłają po odzyskaniu połączenia – bez duplikatów. Nowe e-maile z awizacjami nie dotrą do czasu połączenia; sprawdzaj wtedy awizacje według listy podręcznej."),
  H1("Koniec zmiany"),
  N("Wpis „przekazanie zmiany” w książce służby."), N("Raport zmiany (PDF) – przycisk w książce służby."), N("Wyloguj się."),
];

const KOMENDANT = [
  H1("Zakres uprawnień Komendanta"),
  P("Komendant ma nadzór operacyjny: patrole, polecenia, grafik (w przygotowaniu), awizacje, alarmy, raporty, projekty procedur i kontakt z Adamem. Komendant nie ma domyślnego dostępu do serwera, bazy, konfiguracji systemu ani nadawania uprawnień."),
  H1("Pulpit i patrole"),
  B("Pulpit: awizacje, pojazdy na terenie, alarmy, SOS, patrole dzisiaj i niepełne, polecenia."),
  B("Patrole: wybierz dzień – start, koniec, pracownik, trasa, liczba odczytów, pominięte punkty."),
  B("Pominięcie punktu wysyła powiadomienie automatycznie."),
  H1("Polecenia"),
  N("Wybierz szablon (opcjonalnie), wpisz tytuł i treść."), N("Odbiorca: cała ochrona, wszystkie patrole albo konkretna osoba."), N("Priorytet i termin, potem Wyślij polecenie."),
  B("Historia każdego polecenia pokazuje, kto i kiedy zmienił status. Po terminie polecenie staje się przeterminowane, a Ty dostajesz powiadomienie."),
  H1("Procedury"),
  B("Zapisz projekt procedury (tekst lub PDF) z datą obowiązywania. Każda zmiana to nowa wersja."),
  B("Zatwierdza i publikuje Super Administrator. Widzisz liczbę potwierdzeń zapoznania."),
  H1("Raporty"),
  B("Zakresy: patrole, awizacje, ruch pojazdów, alarmy, polecenia, incydenty, książka służby."),
  B("Okres od–do, statystyka, raport PDF (drukuj do PDF) i CSV do Excela."),
  H1("Alarmy i SOS"),
  WARN("Moduł pożarowy tylko rejestruje i powiadamia – nie zastępuje SSP i nie steruje instalacją."),
  B("SOS z telefonu patrolu przychodzi z sygnałem; potwierdź przyjęcie w zakładce Łączność / SOS."),
];

const ADMINS = [
  H1("Architektura"),
  B("Osobny projekt Supabase SK Nexilis: PostgreSQL z RLS, Auth z TOTP, Realtime, Storage (kosze prywatne sk-files, sk-backups), funkcje Edge."),
  B("Migracje: enterprise/supabase/migrations 0001–0005. Testy: run_tests.sh (169 testów), mail-intake/run_integration_test.sh."),
  B("Funkcje Edge: admin-invite, admin-mfa-reset, admin-backup, mail-intake (--no-verify-jwt)."),
  B("Klienci: Administrator Studio i RENGER Operacje (statyczne HTML), programy Windows (Electron 33, ia32), Android (Flutter)."),
  H1("Sekrety"),
  T(["Sekret", "Gdzie", "Do czego"], [
    ["SUPABASE_SERVICE_ROLE_KEY", "Dostarcza Supabase funkcjom Edge", "Zaproszenia, reset 2FA, kopie, poczta – nigdy w kliencie"],
    ["RENGER_IMAP_PASSWORD", "Secrets funkcji Edge", "Hasło skrzynki służbowej"],
    ["RENGER_CRON_SECRET + vault renger_cron_secret", "Secrets + Vault", "Uwierzytelnienie harmonogramu poczty"],
    ["Klucz publiczny (publishable)", "config.js / ekran pierwszego uruchomienia", "Jedyny klucz w klientach"]], [3200, 3000, 3438]),
  H1("Budowanie"),
  B("Windows 32-bit: enterprise/desktop – npm install, ./build-windows.sh (bez Wine). Wynik: dist/out/01_START, 02_WINDOWS, SHA256SUMS.txt."),
  B("Android: .github/workflows/android-enterprise.yml (wymaga działającego GitHub Actions)."),
  B("Podpisy: brak certyfikatu podpisu kodu i klucza APK SK Nexilis – instalatory oznaczone jako niepodpisane."),
  H1("Utrzymanie"),
  B("Aktualizacja: nowa wersja instalatora; przed aktualizacją kopia danych i konfiguracji. Powrót do poprzedniej wersji: instalator poprzedniej wersji (przechowuj na pendrive)."),
  B("Diagnostyka w Studio: odpowiedź bazy, schemat, Realtime, funkcje Edge, ostatnia kopia, urządzenia bez kontaktu."),
  B("Audyt: tylko do dopisywania – także właściciel bazy nie zmieni wpisów."),
  B("Zmiany kodu: repozytorium RENGER-ADMI, gałąź sk-nexilis-enterprise; pliki CLAUDE.md, POSTEP_PRAC.md, TODO.md opisują stan prac."),
];

const LICENCJA = fs.readFileSync(path.join(__dirname, "..", "desktop", "LICENCJA.txt"), "utf8").replace(/^\ufeff/, "").split(/\r?\n/).filter(l => l.trim()).map(l => P(l));

Promise.all([
  doc("RENGER_Przewodnik_Adam_Burdzy.docx", "Przewodnik Super Administratora", "Administrator Studio · Manager · bezpieczeństwo", "dla: Adam Burdzy, SK Nexilis Poland", ADAM),
  doc("RENGER_Instrukcja_Ochrona.docx", "Instrukcja – Ochrona", "RENGER OCHRONA", "dla: pracownicy ochrony", OCHRONA),
  doc("RENGER_Instrukcja_Komendant.docx", "Instrukcja – Komendant", "RENGER MANAGER (nadzór operacyjny)", "dla: Komendant", KOMENDANT),
  doc("RENGER_Instrukcja_Administratorzy.docx", "Instrukcja – Administratorzy", "Wdrożenie, sekrety, budowanie, utrzymanie", "dla: administratorzy IT SK Nexilis", ADMINS),
  doc("RENGER_Licencja_Enterprise_Lifetime.docx", "Licencja Enterprise Lifetime", "Wzór do weryfikacji prawnej", "SK Nexilis Poland · CCTVG", LICENCJA),
]).then(() => console.log("docx gotowe"));
