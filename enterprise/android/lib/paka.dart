// RENGER RC 1.4: kontrola paki – zdjęcie na wjeździe, to samo ujęcie na wyjeździe, zaznaczone różnice, decyzja pracownika.
part of 'main.dart';

class PakaPage extends StatefulWidget {
  const PakaPage({super.key});
  @override
  State<PakaPage> createState() => _PakaPageState();
}

class _PakaPageState extends State<PakaPage> {
  final tablica = TextEditingController();
  List<Map<String, dynamic>> otwarte = [];
  bool praca = false;

  @override
  void initState() {
    super.initState();
    laduj();
  }

  Future<void> laduj() async {
    try {
      final r = await Sync.i.db.from('sk_cargo_checks').select('id,plate,entry_at,entry_photo,entry_note').eq('status', 'otwarta').order('entry_at', ascending: false).limit(100);
      // wpisy z tego telefonu, które czekają jeszcze w kolejce
      final wKolejce = Sync.i.queue.where((q) => q['table'] == 'sk_cargo_checks').map((q) => Map<String, dynamic>.from(q['row']));
      final zamykane = Sync.i.queue.where((q) => q['fn'] == 'sk_cargo_close').map((q) => q['args']['p_id']).toSet();
      final ids = r.map((e) => e['id']).toSet();
      await Sync.i.putCache('paka', [...wKolejce.where((e) => !ids.contains(e['id'])), ...r].where((e) => !zamykane.contains(e['id'])).toList());
    } catch (_) {}
    if (mounted) setState(() => otwarte = ((Sync.i.cache['paka'] ?? []) as List).map((e) => Map<String, dynamic>.from(e)).toList());
  }

  Future<void> odczytaj() async {
    final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
    if (x == null) return;
    setState(() => praca = true);
    final t = await odczytajTablice(x.path);
    if (!mounted) return;
    setState(() => praca = false);
    if (t == null) return toast(context, 'Nie odczytano tablicy – wpisz ręcznie', color: kWarn);
    tablica.text = t;
    setState(() {});
  }

  Future<void> wjazd() async {
    final p = normPlate(tablica.text);
    if (p.length < 4) return toast(context, 'Najpierw numer rejestracyjny');
    if (otwarte.any((e) => e['plate'] == p) && !await potwierdz(context, 'Pojazd już wjechał', '$p ma otwartą kontrolę. Zrobić nowe zdjęcie wjazdowe?')) return;
    if (!mounted) return;
    final plik = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => AparatPage(tytul: 'WJAZD · $p')));
    if (plik == null || !mounted) return;
    final id = uuid4(), path = '${Sync.i.uid}/paka/${id}_wjazd.jpg';
    await Sync.i.zapiszLokalnie(plik, path);
    final row = {'id': id, 'plate': p, 'entry_photo': path, 'entry_by': Sync.i.uid, 'entry_at': DateTime.now().toUtc().toIso8601String()};
    await Sync.i.putCache('paka', [row, ...otwarte]);
    await Sync.i.upload(plik, path, 'sk_cargo_checks', row, direct: true);
    if (!mounted) return;
    tablica.clear();
    toast(context, Sync.i.queue.isEmpty ? 'Zapisano pakę na wjeździe: $p' : 'Zapisano w telefonie – wyślę po połączeniu', color: kOk);
    laduj();
  }

  Future<void> wyjazd(Map<String, dynamic> k) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => WyjazdPage(kontrola: k)));
    laduj();
  }

  @override
  Widget build(BuildContext context) {
    final p = normPlate(tablica.text);
    final lista = p.isEmpty ? otwarte : otwarte.where((e) => (e['plate'] as String).contains(p)).toList();
    return Scaffold(
      appBar: AppBar(backgroundColor: kPanel, title: const Text('Kontrola paki'), actions: [IconButton(onPressed: laduj, icon: const Icon(Icons.refresh))]),
      body: Column(children: [
        const StanPolaczenia(),
        Expanded(
            child: ListView(padding: const EdgeInsets.all(14), children: [
          TextField(
              controller: tablica,
              onChanged: (_) => setState(() {}),
              textCapitalization: TextCapitalization.characters,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 3),
              decoration: InputDecoration(labelText: 'Numer rejestracyjny', suffixIcon: IconButton(onPressed: praca ? null : odczytaj, icon: const Icon(Icons.camera_alt), tooltip: 'Odczytaj z tablicy'))),
          const SizedBox(height: 12),
          ElevatedButton.icon(onPressed: praca ? null : wjazd, icon: const Icon(Icons.login), label: const Text('WJAZD – ZDJĘCIE PAKI')),
          const SizedBox(height: 18),
          const Text('Na terenie – czekają na wyjazd', style: TextStyle(fontWeight: FontWeight.w800)),
          if (lista.isEmpty) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Brak pojazdów.', style: TextStyle(color: kMuted))),
          for (final k in lista)
            Card(
                color: kPanel,
                child: ListTile(
                    title: Text(k['plate'], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 2)),
                    subtitle: Text('wjazd ${dataCzas(DateTime.parse(k['entry_at']).toLocal())}'),
                    trailing: const Text('WYJAZD ›', style: TextStyle(color: kAcc, fontWeight: FontWeight.w800)),
                    onTap: () => wyjazd(k))),
        ])),
      ]),
    );
  }
}

/// Aparat. Na wyjeździe pokazuje półprzezroczyste zdjęcie z wjazdu, aby zrobić to samo ujęcie.
class AparatPage extends StatefulWidget {
  const AparatPage({super.key, required this.tytul, this.wzor});
  final String tytul;
  final String? wzor;
  @override
  State<AparatPage> createState() => _AparatPageState();
}

class _AparatPageState extends State<AparatPage> with WidgetsBindingObserver {
  CameraController? cam;
  String? blad;
  double nakladka = .4;
  bool praca = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // stałe położenie telefonu: oba zdjęcia mają ten sam układ
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    start();
  }

  Future<void> start() async {
    try {
      final c = await availableCameras();
      final k = CameraController(c.firstWhere((x) => x.lensDirection == CameraLensDirection.back, orElse: () => c.first), ResolutionPreset.veryHigh, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await k.initialize();
      await k.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (!mounted) {
        await k.dispose();
        return;
      }
      setState(() => cam = k);
    } catch (e) {
      if (mounted) setState(() => blad = 'Brak dostępu do aparatu. Zezwól na aparat w ustawieniach telefonu.');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.inactive || s == AppLifecycleState.paused) {
      final k = cam;
      if (k != null) {
        setState(() => cam = null);
        k.dispose();
      }
    } else if (s == AppLifecycleState.resumed && cam == null) {
      start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    cam?.dispose();
    super.dispose();
  }

  Future<void> zrob() async {
    if (cam == null || praca) return;
    setState(() => praca = true);
    try {
      final x = await cam!.takePicture();
      final d = await compute(przygotujZdjecie, await File(x.path).readAsBytes());
      final f = File('${(await getApplicationDocumentsDirectory()).path}/paka_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await f.writeAsBytes(d, flush: true);
      if (mounted) Navigator.pop(context, f.path);
    } catch (e) {
      if (mounted) {
        setState(() => praca = false);
        toast(context, 'Nie zrobiono zdjęcia: $e', color: kRed);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: kPanel, title: Text(widget.tytul)),
      body: Column(children: [
        Padding(
            padding: const EdgeInsets.all(10),
            child: Text(widget.wzor == null ? 'Stań za pojazdem na środku. Cała paka ma być w kadrze.' : 'Ustaw się tak, aby paka pokryła się z przezroczystym zdjęciem z wjazdu.', textAlign: TextAlign.center)),
        Expanded(
            child: Center(
                child: blad != null
                    ? Text(blad!, textAlign: TextAlign.center)
                    : cam == null
                        ? const CircularProgressIndicator()
                        : CameraPreview(cam!,
                            child: widget.wzor == null ? null : Positioned.fill(child: IgnorePointer(child: Opacity(opacity: nakladka, child: Image.file(File(widget.wzor!), fit: BoxFit.cover))))))),
        if (widget.wzor != null) Slider(value: nakladka, max: .8, onChanged: (v) => setState(() => nakladka = v)),
        SafeArea(
            top: false,
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(width: double.infinity, child: ElevatedButton.icon(onPressed: cam == null || praca ? null : zrob, icon: const Icon(Icons.camera), label: Text(praca ? 'Zapisuję…' : 'ZRÓB ZDJĘCIE'))))),
      ]));
}

class WyjazdPage extends StatefulWidget {
  const WyjazdPage({super.key, required this.kontrola});
  final Map<String, dynamic> kontrola;
  @override
  State<WyjazdPage> createState() => _WyjazdPageState();
}

class _WyjazdPageState extends State<WyjazdPage> {
  String? wzor, zdjecie, sciezka, wynik, blad;
  WynikPorownania? por;
  Map? ai;
  bool praca = true, aiPraca = false;
  final uwagi = TextEditingController();

  String get plate => widget.kontrola['plate'];

  @override
  void initState() {
    super.initState();
    pobierz();
  }

  Future<void> pobierz() async {
    setState(() {
      praca = true;
      blad = null;
    });
    try {
      wzor = await Sync.i.plikLokalny(widget.kontrola['entry_photo']);
    } catch (_) {
      blad = 'Nie można pobrać zdjęcia z wjazdu. Sprawdź internet i spróbuj ponownie.';
    }
    if (mounted) setState(() => praca = false);
  }

  Future<void> zrob() async {
    final f = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => AparatPage(tytul: 'WYJAZD · $plate', wzor: wzor)));
    if (f == null || !mounted) return;
    setState(() {
      zdjecie = f;
      por = null;
      ai = null;
      wynik = null;
      praca = true;
    });
    WynikPorownania w;
    try {
      w = await compute(porownajPliki, [await File(wzor!).readAsBytes(), await File(f).readAsBytes()]);
    } catch (_) {
      w = const WynikPorownania(0, [], false);
    }
    if (!mounted) return;
    setState(() {
      por = w;
      praca = false;
    });
    if (!w.ok || w.strefy.isNotEmpty) alarmDzwiek();
    sciezka = '${Sync.i.uid}/paka/${widget.kontrola['id']}_wyjazd_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await Sync.i.wyslijPlik(f, sciezka!);
    zapytajAi();
  }

  /// Opcjonalny opis różnic – tylko gdy firma włączyła go na swoim serwerze.
  Future<void> zapytajAi() async {
    if (!Sync.i.online || Sync.i.queue.isNotEmpty) return;
    final s = sciezka;
    setState(() => aiPraca = true);
    try {
      final r = await Sync.i.db.functions.invoke('kontrola-paki-ai', body: {'check_id': widget.kontrola['id'], 'exit_photo': s});
      if (mounted && s == sciezka && r.data is Map && r.data['ai'] is Map) setState(() => ai = r.data['ai']);
    } catch (_) {}
    if (mounted) setState(() => aiPraca = false);
  }

  Future<void> zapisz() async {
    if (wynik == null) return toast(context, 'Wybierz wynik kontroli');
    if (wynik != 'zgodny' && uwagi.text.trim().isEmpty) return toast(context, 'Opisz krótko, co się nie zgadza');
    setState(() => praca = true);
    await Sync.i.rpcQueued('sk_cargo_close', {
      'p_id': widget.kontrola['id'], 'p_exit_photo': sciezka, 'p_verdict': wynik, 'p_analysis': por?.toJson(),
      'p_note': uwagi.text.trim(), 'p_exit_at': DateTime.now().toUtc().toIso8601String(),
    });
    if (!mounted) return;
    toast(context, Sync.i.queue.isNotEmpty ? 'Zapisano w telefonie – wyślę po połączeniu' : wynik == 'zgodny' ? 'Paka zgodna – zapisano' : 'Zapisano. Komendant i Manager dostali powiadomienie.', color: wynik == 'zgodny' ? kOk : kWarn);
    Navigator.pop(context);
  }

  Widget foto(String t, String p, {List<Strefa> strefy = const []}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        InteractiveViewer(
            maxScale: 5,
            child: Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(File(p))),
              Positioned.fill(
                  child: LayoutBuilder(
                      builder: (_, c) => Stack(children: [
                            for (final s in strefy)
                              Positioned(
                                  left: s.x * c.maxWidth, top: s.y * c.maxHeight, width: s.w * c.maxWidth, height: s.h * c.maxHeight,
                                  child: Container(decoration: BoxDecoration(border: Border.all(color: kRed, width: 3), borderRadius: BorderRadius.circular(6))))
                          ]))),
            ])),
      ]);

  Widget wybor(String v, String t, Color k) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: OutlinedButton(
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52), side: BorderSide(color: k, width: wynik == v ? 4 : 1), backgroundColor: wynik == v ? k.withOpacity(.3) : null, foregroundColor: Colors.white),
          onPressed: () => setState(() => wynik = v),
          child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800))));

  @override
  Widget build(BuildContext context) {
    final w = por;
    final (kolor, opis) = w == null
        ? (kMuted, '')
        : !w.ok
            ? (kWarn, 'Ujęcia za bardzo się różnią. Zrób zdjęcie jeszcze raz albo porównaj sam.')
            : w.strefy.isEmpty
                ? (kOk, 'Nie widać różnic. Sprawdź też wzrokiem.')
                : (kRed, 'Miejsca do sprawdzenia: ${w.strefy.length} (czerwone ramki).');
    return Scaffold(
      appBar: AppBar(backgroundColor: kPanel, title: Text('Wyjazd · $plate')),
      body: Column(children: [
        const StanPolaczenia(),
        if (praca) const LinearProgressIndicator(color: kAcc),
        Expanded(
            child: ListView(padding: const EdgeInsets.all(14), children: [
          if (blad != null) ...[Text(blad!, style: const TextStyle(color: kWarn)), const SizedBox(height: 10), ElevatedButton(onPressed: pobierz, child: const Text('Spróbuj ponownie'))],
          if (wzor != null) ...[
            if (w != null) Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: kolor.withOpacity(.2), border: Border.all(color: kolor, width: 2), borderRadius: BorderRadius.circular(10)), child: Text(opis, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800))),
            foto('WJAZD', wzor!, strefy: w?.strefy ?? const []),
            const SizedBox(height: 12),
            if (zdjecie != null) foto('WYJAZD', zdjecie!),
            const SizedBox(height: 12),
            ElevatedButton.icon(onPressed: praca ? null : zrob, icon: const Icon(Icons.camera_alt), label: Text(zdjecie == null ? 'ZRÓB ZDJĘCIE PAKI' : 'POWTÓRZ ZDJĘCIE')),
          ],
          if (aiPraca) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Sprawdzam opis różnic…', style: TextStyle(color: kMuted))),
          if (ai != null)
            Card(
                color: kPanel,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text([
                      'Opis AI (pomocniczy): ${ai!['opis'] ?? ''}',
                      for (final (k, t) in [('brakuje', 'Brakuje'), ('doszlo', 'Doszło'), ('przesuniete', 'Przesunięte'), ('podejrzane', 'Podejrzane')])
                        if (ai![k] is List && (ai![k] as List).isNotEmpty) '$t: ${(ai![k] as List).join(', ')}',
                    ].join('\n')))),
          if (w != null) ...[
            const SizedBox(height: 16),
            const Text('Twoja decyzja', style: TextStyle(fontWeight: FontWeight.w800)),
            wybor('zgodny', 'PAKA ZGODNA', kOk),
            wybor('roznica', 'JEST RÓŻNICA', kWarn),
            wybor('podejrzane', 'COŚ PODEJRZANEGO', kRed),
            const SizedBox(height: 10),
            TextField(controller: uwagi, maxLength: 1000, maxLines: 3, decoration: const InputDecoration(labelText: 'Uwagi (co brakuje, co doszło)')),
            ElevatedButton(onPressed: praca ? null : zapisz, child: const Text('ZAPISZ WYJAZD')),
          ],
        ])),
      ]),
    );
  }
}
