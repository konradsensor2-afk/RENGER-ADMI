// SK NEXILIS POLAND · RENGER MANAGER / OCHRONA · RENGER SECURITY ENTERPRISE · By CCTVG
// Manager i Ochrona na Androida (wybór: przygotuj.sh manager|ochrona → program.dart): te same ekrany co w programie na Windows, połączone z serwerem firmowym w sieci Wi-Fi firmy.
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'most.dart';
import 'program.dart';
import 'serwer.dart';

const kBg = Color(0xFF0D0F12), kPanel = Color(0xFF161A20), kAcc = Color(0xFFFF5A1F);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final s = await SerwerFirmowy.wczytaj();
  s?.zaufaj();
  runApp(ManagerApp(serwer: s));
}

class ManagerApp extends StatelessWidget {
  const ManagerApp({super.key, this.serwer});
  final SerwerFirmowy? serwer;
  @override
  Widget build(BuildContext context) => MaterialApp(
      title: 'RENGER $kNazwa',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.dark(primary: kAcc, secondary: kAcc, surface: kPanel),
        elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(backgroundColor: kAcc, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18), textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
        inputDecorationTheme: const InputDecorationTheme(filled: true, fillColor: Color(0xFF0F1216), border: OutlineInputBorder()),
      ),
      home: Start(serwer: serwer));
}

class Start extends StatefulWidget {
  const Start({super.key, this.serwer});
  final SerwerFirmowy? serwer;
  @override
  State<Start> createState() => _StartState();
}

class _StartState extends State<Start> {
  late SerwerFirmowy? serwer = widget.serwer;
  @override
  Widget build(BuildContext context) => serwer == null
      ? PolaczSerwerPage(
          naglowek: const Column(children: [
            Text('SK NEXILIS POLAND', style: TextStyle(color: kAcc, letterSpacing: 4, fontWeight: FontWeight.w800, fontSize: 13)),
            SizedBox(height: 4),
            Text('RENGER $kNazwaDuza', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            Text('RENGER SECURITY ENTERPRISE · By CCTVG', style: TextStyle(color: Color(0xFF8D98A6), fontSize: 12)),
          ]),
          gotowe: (s) async => setState(() => serwer = s))
      : Ekran(
          key: ValueKey(serwer!.odcisk + serwer!.host),
          serwer: serwer!,
          zmien: () async {
            await SerwerFirmowy.usun();
            if (mounted) setState(() => serwer = null);
          });
}

class Ekran extends StatefulWidget {
  const Ekran({super.key, required this.serwer, required this.zmien});
  final SerwerFirmowy serwer;
  final VoidCallback zmien;
  @override
  State<Ekran> createState() => _EkranState();
}

class _EkranState extends State<Ekran> {
  late final Most most = Most(widget.serwer, (p) async => (await rootBundle.load('assets/www/$p')).buffer.asUint8List());
  WebViewController? web;
  String? blad;

  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    try {
      await most.start(port: kPort);
      final w = WebViewController();
      await w.setJavaScriptMode(JavaScriptMode.unrestricted);
      await w.setBackgroundColor(kBg);
      await w.addJavaScriptChannel('Telefon', onMessageReceived: (m) => polecenie(m.message));
      await w.setNavigationDelegate(NavigationDelegate(onNavigationRequest: (r) => r.url.startsWith('${most.adres}/') || r.url == 'about:blank' ? NavigationDecision.navigate : NavigationDecision.prevent));
      await w.setOnJavaScriptAlertDialog((r) async => okno(r.message, false));
      await w.setOnJavaScriptConfirmDialog((r) async => await okno(r.message, true) ?? false);
      final p = w.platform;
      if (p is AndroidWebViewController) {
        if (kProba) await AndroidWebViewController.enableDebugging(true); // tylko wersja do testów w emulatorze
        await p.setMediaPlaybackRequiresUserGesture(false); // sygnał przy alarmie i SOS
        await p.setOnShowFileSelector((_) async {
          final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'PDF', extensions: ['pdf'], mimeTypes: ['application/pdf'])]);
          return f == null ? [] : [Uri.file(f.path).toString()];
        });
      }
      await w.loadRequest(Uri.parse('${most.adres}/operacje/index.html?app=$kProgram'));
      if (mounted) setState(() => web = w);
    } catch (e) {
      if (mounted) setState(() => blad = 'Nie uruchomiono programu: $e');
    }
  }

  Future<bool?> okno(String t, bool pytanie) => showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(content: Text(t), actions: [
            if (pytanie) TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Anuluj')),
            ElevatedButton(onPressed: () => Navigator.pop(c, true), child: const Text('OK')),
          ]));

  /// Plik z ekranu (zestawienie godzin, zdjęcie, PDF) → okno udostępniania telefonu.
  Future<void> polecenie(String m) async {
    try {
      final d = jsonDecode(m) as Map;
      if (d['co'] == 'serwer') return widget.zmien();
      final nazwa = (d['nazwa'] as String? ?? '').replaceAll(RegExp(r'[^\w .-]+', unicode: true), '_');
      final f = File('${(await getTemporaryDirectory()).path}/${nazwa.isEmpty ? 'RENGER' : nazwa}');
      if (d['co'] == 'zapisz') {
        await f.writeAsString(d['tekst'] as String, flush: true);
      } else {
        final u = Uri.parse(d['url'] as String);
        if (u.origin != most.adres) return;
        final r = await (await HttpClient().getUrl(u)).close();
        if (r.statusCode != 200) throw 'serwer odpowiedział ${r.statusCode}';
        await r.pipe(f.openWrite());
      }
      await Share.shareXFiles([XFile(f.path)]);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Nie otwarto pliku: $e')));
    }
  }

  Future<void> wstecz() async {
    final r = await web?.runJavaScriptReturningResult('(() => { const o = document.querySelector(".okno,.pytaj"); if (o) { o.remove(); return "tak"; } if (typeof current !== "undefined" && current !== "dash" && !document.getElementById("viewApp").classList.contains("hidden")) { openSec("dash"); return "tak"; } return "nie"; })()');
    if ('$r'.contains('nie')) await SystemNavigator.pop();
  }

  @override
  void dispose() {
    most.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: false,
      onPopInvokedWithResult: (wyszedl, _) {
        if (!wyszedl) wstecz();
      },
      child: Scaffold(
          body: SafeArea(
              child: blad != null
                  ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(blad!, textAlign: TextAlign.center), const SizedBox(height: 16), ElevatedButton(onPressed: widget.zmien, child: const Text('Wybierz serwer'))])))
                  : web == null
                      ? const Center(child: CircularProgressIndicator())
                      : WebViewWidget(controller: web!))));
}
