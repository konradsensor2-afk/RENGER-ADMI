// SK NEXILIS POLAND · RENGER NFC PATROL · RENGER SECURITY ENTERPRISE · By CCTVG
// Aplikacja Android dla dwóch telefonów służbowych: indywidualne konta, rejestracja urządzenia,
// służba, patrol NFC, ANPR z ręczną zgodą na zdjęcie, zgłoszenia, polecenia, procedury, SOS, łączność, praca offline.
// Baza: osobny projekt Supabase SK Nexilis (schemat sk_*). Bez telemetrii i zdalnej blokady CCTVG.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'most.dart';
import 'porownanie.dart';
import 'serwer.dart';
import 'sugestia.dart';

part 'paka.dart';

const appVersion = '4.4.0';
// Logowanie: Supabase CCTVG (tylko e-mail i rola). Klucz publiczny. Dane trafiają na serwer firmowy.
const kKontaUrl = 'https://asuczudczefjjrubjxzh.supabase.co';
const kKontaKey = 'sb_publishable_qb0NHn3POt1PHyFkCdxOkA_J8zOPK85';

class SerwerBlad implements Exception {
  SerwerBlad(this.tekst, {this.odmowa = false, this.brak = false});
  final String tekst;
  final bool odmowa, brak;
}

const kBg = Color(0xFF0D0F12);
const kPanel = Color(0xFF161A20);
const kAcc = Color(0xFFFF5A1F);
const kRed = Color(0xFFE3262B);
const kOk = Color(0xFF2FBF71);
const kWarn = Color(0xFFF2B233);
const kMuted = Color(0xFF8D98A6);

String two(int n) => n.toString().padLeft(2, '0');
String hhmm(DateTime t) => '${two(t.hour)}:${two(t.minute)}';
String dataCzas(DateTime t) => '${two(t.day)}.${two(t.month)} ${hhmm(t)}';
String normPlate(String p) => p.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
String uuid4() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

// ---------------- odczyt tablicy rejestracyjnej (ML Kit, w telefonie, bez internetu) ----------------
final _wzorTablicy = RegExp(r'^[A-Z]{1,3}[0-9A-Z]{3,6}$');
int _ocena(String k) {
  if (!_wzorTablicy.hasMatch(k) || !RegExp(r'[0-9]').hasMatch(k)) return -1;
  var o = 0;
  if (k.length == 7 || k.length == 8) o += 5;
  if (RegExp(r'^[A-Z]{2,3}[0-9]').hasMatch(k)) o += 3;
  if (RegExp(r'^[A-Z]{2,3}[0-9A-Z]{4,5}$').hasMatch(k)) o += 2;
  if (RegExp(r'[0-9]{3,}').hasMatch(k)) o += 1;
  return o;
}

Future<String?> odczytajTablice(String sciezka) async {
  final rec = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final wynik = await rec.processImage(InputImage.fromFilePath(sciezka));
    final kandydaci = <String>[];
    for (final b in wynik.blocks) {
      for (final l in b.lines) {
        var t = l.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9 ]'), ' ').trim();
        t = t.replaceFirst(RegExp(r'^PL\s+'), '');
        final zw = t.replaceAll(' ', '');
        kandydaci.add(zw.startsWith('PL') && zw.length >= 9 ? zw.substring(2) : zw);
        final cz = t.split(RegExp(r'\s+'));
        for (var i = 0; i + 1 < cz.length; i++) {
          kandydaci.add(cz[i] + cz[i + 1]);
        }
      }
    }
    String? najlepszy;
    var max = 0;
    for (final k in kandydaci) {
      final o = _ocena(k);
      if (o > max) {
        max = o;
        najlepszy = k;
      }
    }
    return najlepszy;
  } catch (_) {
    return null;
  } finally {
    rec.close();
  }
}

// =====================================================================
// Synchronizacja: kolejka offline (zapisy z client_uuid → bez duplikatów)
// =====================================================================
class Sync extends ChangeNotifier {
  Sync._();
  static final Sync i = Sync._();
  static const _qKey = 'renger_queue_v1';
  static const _cacheKey = 'renger_cache_v1';
  List<Map<String, dynamic>> queue = [];
  Map<String, dynamic> cache = {};
  bool online = true;
  DateTime? lastSync;
  String? lastError;
  bool _flushing = false;
  Timer? _timer;
  StreamSubscription? _siec;
  SharedPreferences? _p;

  SupabaseClient get konto => Supabase.instance.client;

  /// RC 1.6: własny serwer firmowy (konta i dane w jednym miejscu). null = konto w Supabase CCTVG.
  SerwerFirmowy? firmowy;
  bool get wlasny => firmowy != null;
  SupabaseClient? _srv;
  String? _srvUrl, _srvKey, _srvUid;
  bool get maSerwer => _srv != null;
  SupabaseClient get db => _srv ?? (throw SerwerBlad('Serwer firmowy nie jest podłączony', brak: true));
  String? get uid => _srvUid; // identyfikator na serwerze firmowym

  void _otworz(String url, String key) {
    if (_srv != null && _srvUrl == url && _srvKey == key) return;
    _srv?.dispose();
    _srvUrl = url;
    _srvKey = key;
    _srv = SupabaseClient(url, key, authOptions: const AuthClientOptions(autoRefreshToken: true, authFlowType: AuthFlowType.implicit));
  }

  /// Wymienia logowanie z Supabase CCTVG na sesję serwera firmowego (sprawdza też blokadę konta).
  Future<void> polaczSerwer() async {
    if (wlasny) {
      if (konto.auth.currentSession == null) throw SerwerBlad('Zaloguj się ponownie', odmowa: true);
      final w = await konto.rpc('sk_whoami');
      if (w is! Map || w['is_active'] != true) throw SerwerBlad('To konto zostało zablokowane albo wylogowane przez administratora', odmowa: true);
      _srv = konto;
      _srvUrl = firmowy!.url;
      _srvKey = firmowy!.klucz;
      _srvUid = konto.auth.currentUser!.id;
      await _p?.setString('srv_uid', _srvUid!);
      return;
    }
    final info = await konto.rpc('sk_server_info');
    if (info is! Map || info['url'] is! String || info['publishable'] is! String) {
      throw SerwerBlad('Serwer firmowy nie jest jeszcze podłączony. Ustawia go administrator w Server Configuration.', brak: true);
    }
    _otworz(info['url'], info['publishable']);
    try {
      final r = await _srv!.functions.invoke('most-logowania', body: {'token': konto.auth.currentSession?.accessToken ?? ''});
      final d = r.data as Map;
      await _srv!.auth.setSession(d['refresh_token']);
      _srvUid = d['user_id'];
    } on FunctionException catch (e) {
      final t = e.details is Map ? (e.details['error'] ?? '').toString() : '';
      if (e.status == 401 || e.status == 403) {
        await wylogujSerwer();
        throw SerwerBlad(t.isEmpty ? 'Serwer firmowy odmówił dostępu' : t, odmowa: true);
      }
      throw SerwerBlad(t.isEmpty ? 'Serwer firmowy nie odpowiada (HTTP ${e.status})' : t);
    }
    await _p?.setString('srv_url', _srvUrl!);
    await _p?.setString('srv_key', _srvKey!);
    await _p?.setString('srv_uid', _srvUid!);
  }

  Future<void> wylogujSerwer() async {
    if (!wlasny) {
      try {
        await _srv?.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
    }
    _srvUid = null;
    await _p?.remove('srv_uid');
  }

  // ---------------- zdjęcia paki ----------------
  Future<File> _plik(String path) async => File('${(await getApplicationDocumentsDirectory()).path}/cache_${path.replaceAll('/', '_')}');
  Future<void> zapiszLokalnie(String zrodlo, String path) async => File(zrodlo).copy((await _plik(path)).path);
  Future<String> plikLokalny(String path) async {
    final f = await _plik(path);
    if (!await f.exists()) await f.writeAsBytes(await db.storage.from('sk-files').download(path), flush: true);
    return f.path;
  }

  /// Usuwa z telefonu zdjęcia paki starsze niż 7 dni (nie rusza czekających na wysłanie).
  Future<void> sprzataj() async {
    try {
      final czeka = queue.map((q) => q['file']).toSet();
      await for (final f in (await getApplicationDocumentsDirectory()).list()) {
        final n = f.path.split('/').last;
        if (f is File && (n.startsWith('cache_') || n.startsWith('paka_')) && !czeka.contains(f.path) && DateTime.now().difference(await f.lastModified()).inDays > 7) await f.delete();
      }
    } catch (_) {}
  }

  Future<void> wyslijPlik(String localPath, String storagePath) async {
    queue.add({'t': 'file', 'file': localPath, 'path': storagePath, 'direct': true});
    await _save();
    await flush();
  }

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    try {
      queue = (jsonDecode(_p!.getString(_qKey) ?? '[]') as List).cast<Map<String, dynamic>>();
      cache = Map<String, dynamic>.from(jsonDecode(_p!.getString(_cacheKey) ?? '{}') as Map);
    } catch (_) {}
    if (wlasny) {
      _srv = konto;
      _srvUrl = firmowy!.url;
      _srvKey = firmowy!.klucz;
    } else {
      final u = _p!.getString('srv_url'), k = _p!.getString('srv_key');
      if (u != null && k != null) _otworz(u, k);
    }
    _srvUid = _p!.getString('srv_uid');
    sprzataj();
    final ls = _p!.getString('renger_last_sync');
    if (ls != null) lastSync = DateTime.tryParse(ls);
    final c = await Connectivity().checkConnectivity();
    online = !c.contains(ConnectivityResult.none);
    await _siec?.cancel();
    _siec = Connectivity().onConnectivityChanged.listen((r) {
      online = !r.contains(ConnectivityResult.none);
      notifyListeners();
      if (online) flush();
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => flush());
  }

  Future<void> _save() async {
    await _p?.setString(_qKey, jsonEncode(queue));
    notifyListeners();
  }

  Future<void> putCache(String k, dynamic v) async {
    cache[k] = v;
    await _p?.setString(_cacheKey, jsonEncode(cache));
  }

  /// Zapis wiersza: od razu, a bez internetu – do kolejki.
  Future<bool> insert(String table, Map<String, dynamic> row) async {
    row['client_uuid'] ??= uuid4();
    queue.add({'t': 'upsert', 'table': table, 'row': row});
    await _save();
    await flush();
    return queue.every((q) => q['row']?['client_uuid'] != row['client_uuid']);
  }

  /// Wywołanie funkcji bazy (np. zakończenie patrolu) – także z kolejki.
  Future<void> rpcQueued(String fn, Map<String, dynamic> args) async {
    queue.add({'t': 'rpc', 'fn': fn, 'args': args, 'id': uuid4()});
    await _save();
    await flush();
  }

  /// RC 1.3: plik przez funkcję serwera storage-gateway – trafia do magazynu wybranego w SERVER CONFIGURATION
  /// (NAS, serwer SK Nexilis, S3, R2, Azure lub Supabase). Telefon nie zna haseł do NAS ani kluczy magazynów.
  /// Ponowienie z kolejki offline jest bezpieczne (serwer rozpoznaje ten sam plik po SHA-256).
  /// Zgodność: gdy funkcja nie jest wdrożona (404 bez odpowiedzi gateway) – bezpośrednio Supabase Storage.
  Future<void> _sendFile(Map<String, dynamic> q, File f) async {
    if (q['direct'] == true) {
      await db.storage.from('sk-files').upload(q['path'], f, fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true));
      return;
    }
    final isVehicle = q['table'] == 'sk_vehicle_movements';
    final category = (q['category'] as String?) ?? (isVehicle ? 'anpr_photos' : 'incident_photos');
    // zdjęcie pojazdu jest w kolejce wyłącznie po potwierdzeniu pracownika (ekran „Wysłanie zdjęcia”)
    final consent = isVehicle && q['row']?['photo_consent'] == true ? '1' : '0';
    final base = _srvUrl ?? '';
    final uri = Uri.parse('$base/functions/v1/storage-gateway')
        .replace(queryParameters: {'op': 'put', 'category': category, 'key': q['path'] as String, 'consent': consent});
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final bytes = await f.readAsBytes();
      final req = await client.openUrl('PUT', uri);
      req.headers.set('authorization', 'Bearer ${db.auth.currentSession?.accessToken ?? ''}');
      req.headers.set('apikey', _srvKey ?? '');
      req.headers.contentType = ContentType('image', 'jpeg');
      req.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close().timeout(const Duration(seconds: 90));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode == 200) return;
      String? err;
      try {
        err = (jsonDecode(body) as Map)['error'] as String?;
      } catch (_) {}
      if (res.statusCode == 404 && err == null) {
        await db.storage.from('sk-files').upload(q['path'], f, fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true));
        return;
      }
      throw Exception('Zapis pliku: ${err ?? 'błąd'} (HTTP ${res.statusCode})');
    } finally {
      client.close();
    }
  }

  /// Zdjęcie (tylko po decyzji pracownika) + wiersz zapisywany po wysłaniu pliku.
  Future<void> upload(String localPath, String storagePath, String table, Map<String, dynamic> row, {bool direct = false}) async {
    row['client_uuid'] ??= uuid4();
    queue.add({'t': 'upload', 'file': localPath, 'path': storagePath, 'table': table, 'row': row, 'direct': direct});
    await _save();
    await flush();
  }

  Future<void> flush() async {
    if (_flushing || !online || uid == null || queue.isEmpty) {
      notifyListeners();
      return;
    }
    _flushing = true;
    try {
      if (_srv?.auth.currentSession == null) {
        try {
          await polaczSerwer(); // po starcie bez internetu sesji serwera jeszcze nie ma
        } catch (e) {
          lastError = e is SerwerBlad ? e.tekst : 'Brak połączenia z serwerem firmowym';
          return;
        }
      }
      while (queue.isNotEmpty) {
        final q = queue.first;
        try {
          if (q['t'] == 'upsert') {
            await db.from(q['table']).upsert(q['row'], onConflict: 'client_uuid', ignoreDuplicates: true);
          } else if (q['t'] == 'rpc') {
            await db.rpc(q['fn'], params: Map<String, dynamic>.from(q['args']));
          } else if (q['t'] == 'file') {
            final f = File(q['file']);
            if (await f.exists()) await _sendFile(q, f);
          } else if (q['t'] == 'upload') {
            final f = File(q['file']);
            if (await f.exists()) await _sendFile(q, f);
            await db.from(q['table']).upsert(q['row'], onConflict: 'client_uuid', ignoreDuplicates: true);
          }
          queue.removeAt(0);
          lastError = null;
        } on SocketException {
          online = false;
          break;
        } catch (e) {
          final m = e.toString();
          if (m.contains('SocketException') || m.contains('Failed host lookup') || m.contains('ClientException')) {
            online = false;
            break;
          }
          if (!odrzuconyNaStale(e)) {
            lastError = 'Serwer nie przyjął jeszcze wpisów. Czekają w telefonie.';
            break;
          }
          // Błąd danych (np. brak uprawnień) – nie blokuje kolejki, zostaje zapisany do wglądu
          lastError = m;
          queue.removeAt(0);
        }
        await _save();
      }
      if (queue.isEmpty) {
        lastSync = DateTime.now();
        await _p?.setString('renger_last_sync', lastSync!.toIso8601String());
        await heartbeat();
      }
    } finally {
      _flushing = false;
      notifyListeners();
    }
  }

  // ---------------- urządzenie ----------------
  static const _secure = FlutterSecureStorage();
  String? deviceKey;
  String deviceStatus = 'unknown';

  Future<String> ensureDeviceKey() async {
    deviceKey ??= await _secure.read(key: 'renger_install_key');
    if (deviceKey == null) {
      deviceKey = '${uuid4()}${uuid4()}'.replaceAll('-', '');
      await _secure.write(key: 'renger_install_key', value: deviceKey);
    }
    return deviceKey!;
  }

  Future<void> registerDevice(String label) async {
    final k = await ensureDeviceKey();
    await db.rpc('sk_register_device', params: {'p_label': label, 'p_platform': 'android', 'p_device_key': k, 'p_app_version': appVersion});
    await heartbeat();
  }

  Future<void> heartbeat() async {
    if (!online || uid == null) return;
    try {
      final k = await ensureDeviceKey();
      final r = await db.rpc('sk_device_heartbeat', params: {'p_device_key': k});
      deviceStatus = (r ?? 'unknown').toString();
      await _p?.setString('renger_device_status', deviceStatus);
      notifyListeners();
    } catch (_) {}
  }
}

// =====================================================================
// Aplikacja
// =====================================================================
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final p = await SharedPreferences.getInstance();
  final s = await SerwerFirmowy.wczytaj();
  if (s != null || p.getBool('konto_cctvg') == true) await uruchom(s);
  runApp(RengerApp(gotowe: s != null || p.getBool('konto_cctvg') == true));
}

/// Wpis usuwamy z kolejki tylko, gdy serwer wyraźnie go odrzucił (reguły bazy, zły plik).
/// Awaria serwera, wygasła sesja, inny certyfikat czy przekroczony czas: wpis czeka.
bool odrzuconyNaStale(Object e) {
  if (e is PostgrestException) {
    final k = e.code ?? '';
    if (k.startsWith('PGRST')) return !k.startsWith('PGRST0') && !k.startsWith('PGRST3');
    return RegExp(r'^[0-9A-Z]{5}$').hasMatch(k) && !RegExp('^(08|40|53|55|57|58|XX)').hasMatch(k);
  }
  final h = RegExp(r'HTTP (4\d\d)\b').firstMatch(e is SerwerBlad ? e.tekst : '$e')?[1];
  return h != null && !const {'401', '408', '425', '429'}.contains(h);
}

bool _uruchomione = false;
Most? _most;
Future<void> uruchom(SerwerFirmowy? s) async {
  if (_uruchomione) await Supabase.instance.dispose();
  s?.zaufaj();
  await _most?.stop();
  _most = null;
  if (s != null) {
    _most = Most(s, (_) async => throw const FileSystemException('brak'), zrywaj: true);
    await _most!.start(port: 47821);
  }
  await Supabase.initialize(url: _most?.adres ?? kKontaUrl, anonKey: s?.klucz ?? kKontaKey);
  _uruchomione = true;
  Sync.i.firmowy = s;
  await Sync.i.init();
  Sync.i.deviceStatus = (await SharedPreferences.getInstance()).getString('renger_device_status') ?? 'unknown';
}

/// Pierwsze uruchomienie: wybór serwera. Potem od razu logowanie.
class Brama extends StatefulWidget {
  const Brama({super.key, required this.gotowe});
  final bool gotowe;
  @override
  State<Brama> createState() => _BramaState();
}

class _BramaState extends State<Brama> {
  late bool gotowe = widget.gotowe;
  int nr = 0;

  Future<void> zmien() async {
    if (Sync.i.queue.isNotEmpty) {
      toast(context, 'W telefonie są niewysłane wpisy. Najpierw zaloguj się i poczekaj, aż się wyślą.', color: kWarn);
      return;
    }
    await SerwerFirmowy.usun();
    await (await SharedPreferences.getInstance()).remove('konto_cctvg');
    if (mounted) setState(() => gotowe = false);
  }

  @override
  Widget build(BuildContext context) => gotowe
      ? AuthGate(key: ValueKey(nr), zmienSerwer: zmien)
      : PolaczSerwerPage(
          naglowek: const Brand(),
          gotowe: (s) async {
            await uruchom(s);
            if (mounted) setState(() { gotowe = true; nr++; });
          },
          chmura: () async {
            await (await SharedPreferences.getInstance()).setBool('konto_cctvg', true);
            await uruchom(null);
            if (mounted) setState(() { gotowe = true; nr++; });
          });
}

class RengerApp extends StatelessWidget {
  const RengerApp({super.key, required this.gotowe});
  final bool gotowe;
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'RENGER NFC Patrol',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: kBg,
          colorScheme: const ColorScheme.dark(primary: kAcc, secondary: kAcc, surface: kPanel, error: kRed),
          elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                  backgroundColor: kAcc, foregroundColor: Colors.white, elevation: 6, padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          inputDecorationTheme: const InputDecorationTheme(filled: true, fillColor: Color(0xFF0F1216), border: OutlineInputBorder()),
        ),
        home: Brama(gotowe: gotowe),
      );
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.sub = 'RENGER NFC PATROL'});
  final String sub;
  @override
  Widget build(BuildContext context) => Column(children: [
        const Text('SK NEXILIS POLAND', style: TextStyle(color: kAcc, letterSpacing: 4, fontWeight: FontWeight.w800, fontSize: 13)),
        const SizedBox(height: 4),
        Text(sub, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const Text('RENGER SECURITY ENTERPRISE · By CCTVG', style: TextStyle(color: kMuted, fontSize: 12)),
      ]);
}

void toast(BuildContext c, String t, {Color color = kPanel}) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t), backgroundColor: color, duration: const Duration(seconds: 4)));

Future<bool> potwierdz(BuildContext c, String tytul, String tresc, {String tak = 'Tak'}) async =>
    await showDialog<bool>(
        context: c,
        builder: (_) => AlertDialog(title: Text(tytul), content: Text(tresc), actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Anuluj')),
              ElevatedButton(onPressed: () => Navigator.pop(c, true), child: Text(tak)),
            ])) ??
    false;

Future<void> alarmDzwiek({bool mocny = false}) async {
  await SystemSound.play(SystemSoundType.alert);
  await HapticFeedback.heavyImpact();
  if (mocny) {
    await Future.delayed(const Duration(milliseconds: 300));
    await HapticFeedback.heavyImpact();
    await SystemSound.play(SystemSoundType.alert);
  }
}

// ---------------- logowanie i stan urządzenia ----------------
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.zmienSerwer});
  final VoidCallback zmienSerwer;
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final email = TextEditingController(), kod = TextEditingController(), haslo = TextEditingController(), etykieta = TextEditingController(text: 'Telefon służbowy');
  String? blad, info, serwerBlad;
  bool praca = false, odmowa = false, kodem = false;
  Map<String, dynamic>? profil;

  @override
  void initState() {
    super.initState();
    Sync.i.addListener(_odswiez);
    if (Sync.i.konto.auth.currentSession != null) _start();
  }

  @override
  void dispose() {
    Sync.i.removeListener(_odswiez);
    super.dispose();
  }

  void _odswiez() {
    if (mounted) setState(() {});
  }

  Future<void> _start() async {
    if (mounted) setState(() => praca = true);
    try {
      final p = await Sync.i.konto.rpc('sk_whoami');
      if (p is Map) {
        profil = Map<String, dynamic>.from(p);
        await Sync.i.putCache('profil', profil);
      }
    } catch (_) {
      profil = Sync.i.cache['profil'] == null ? null : Map<String, dynamic>.from(Sync.i.cache['profil']);
    }
    odmowa = false;
    serwerBlad = null;
    try {
      await Sync.i.polaczSerwer();
    } on SerwerBlad catch (e) {
      odmowa = e.odmowa;
      serwerBlad = e.tekst;
    } catch (_) {
      serwerBlad = 'Brak połączenia z serwerem firmowym';
    }
    await Sync.i.heartbeat();
    if (Sync.i.uid != null && serwerBlad == null && Sync.i.deviceStatus == 'unknown') {
      try {
        await Sync.i.registerDevice(etykieta.text.trim().isEmpty ? 'Telefon' : etykieta.text.trim());
      } catch (e) {
        serwerBlad = 'Nie zarejestrowano telefonu: $e';
      }
    }
    Sync.i.flush();
    if (mounted) setState(() => praca = false);
  }

  String? _adres() {
    final e = Sync.i.wlasny ? pelnyLogin(email.text) : email.text.trim().toLowerCase();
    if (RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(e)) return e;
    setState(() => blad = Sync.i.wlasny ? 'Wpisz swój login' : 'Wpisz poprawny e-mail');
    return null;
  }

  Future<void> wyslijKod() async {
    final e = _adres();
    if (e == null) return;
    setState(() {
      praca = true;
      blad = info = null;
    });
    try {
      await Sync.i.konto.auth.signInWithOtp(email: e, shouldCreateUser: false);
      info = 'Jeśli ten e-mail ma konto, kod jest w drodze.';
    } catch (_) {
      blad = 'Nie wysłano e-maila. Poproś administratora o kod.';
    }
    if (mounted) setState(() => praca = false);
  }

  Future<void> zaloguj() async {
    final e = _adres(), k = kod.text.replaceAll(RegExp(r'\s'), '');
    if (e == null) return;
    if (kodem && !RegExp(r'^\d{6,10}$').hasMatch(k)) return setState(() => blad = 'Wpisz kod (same cyfry)');
    if (!kodem && haslo.text.isEmpty) return setState(() => blad = 'Wpisz hasło');
    setState(() {
      praca = true;
      blad = info = null;
    });
    try {
      if (kodem) {
        await Sync.i.konto.auth.verifyOTP(email: e, token: k, type: OtpType.email);
      } else {
        await Sync.i.konto.auth.signInWithPassword(email: e, password: haslo.text);
      }
      kod.clear();
      haslo.clear();
      await _start();
    } on AuthException catch (e) {
      blad = RegExp('Za dużo prób|zablokowane').hasMatch(e.message) ? e.message : kodem ? 'Kod nieprawidłowy lub wygasł. Poproś o nowy.' : 'Błędny login lub hasło';
    } catch (_) {
      blad = Sync.i.wlasny ? 'Brak połączenia z serwerem. Telefon musi być w sieci Wi-Fi firmy.' : 'Brak połączenia. Sprawdź internet.';
    }
    if (mounted) setState(() => praca = false);
  }

  Future<void> wyloguj() async {
    if (Sync.i.queue.isNotEmpty && !await potwierdz(context, 'Niewysłane dane', 'W telefonie jest ${Sync.i.queue.length} niewysłanych wpisów. Wyślą się dopiero po ponownym zalogowaniu tej samej osoby. Wylogować?')) return;
    await Sync.i.wylogujSerwer();
    try {
      await Sync.i.konto.auth.signOut();
    } catch (_) {}
    if (mounted) setState(() => profil = null);
  }

  @override
  Widget build(BuildContext context) {
    if (Sync.i.konto.auth.currentSession == null) {
      return Scaffold(
          body: SafeArea(
              child: ListView(padding: const EdgeInsets.all(20), children: [
        const SizedBox(height: 30),
        const Brand(),
        const SizedBox(height: 24),
        TextField(controller: email, autocorrect: false, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: Sync.i.wlasny ? 'Login' : 'E-mail nadany przez administratora')),
        const SizedBox(height: 10),
        if (!kodem) TextField(controller: haslo, obscureText: true, onSubmitted: (_) => zaloguj(), decoration: const InputDecoration(labelText: 'Hasło')),
        if (kodem) TextField(controller: kod, keyboardType: TextInputType.number, style: const TextStyle(fontSize: 24, letterSpacing: 4), decoration: const InputDecoration(labelText: 'Jednorazowy kod')),
        const SizedBox(height: 10),
        TextField(controller: etykieta, decoration: const InputDecoration(labelText: 'Nazwa tego telefonu (przy pierwszym logowaniu)')),
        if (blad != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(blad!, style: const TextStyle(color: kRed))),
        if (info != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(info!, style: const TextStyle(color: kOk))),
        const SizedBox(height: 16),
        ElevatedButton(onPressed: praca ? null : zaloguj, child: Text(praca ? 'Proszę czekać…' : 'Zaloguj')),
        TextButton(onPressed: praca ? null : () => setState(() { kodem = !kodem; blad = info = null; }), child: Text(kodem ? 'Mam hasło' : 'Mam kod')),
        if (kodem && !Sync.i.wlasny) TextButton(onPressed: praca ? null : wyslijKod, child: const Text('Wyślij kod na e-mail')),
        const SizedBox(height: 8),
        Text(Sync.i.wlasny ? 'Nie pamiętasz loginu lub hasła? Nowe nada administrator w Konfiguracji serwera.\nSerwer: ${Sync.i.firmowy!.nazwa}' : 'Konto: Supabase CCTVG', textAlign: TextAlign.center, style: const TextStyle(color: kMuted, fontSize: 13)),
        TextButton(onPressed: praca ? null : widget.zmienSerwer, child: const Text('Zmień serwer')),
      ])));
    }
    if (odmowa || Sync.i.uid == null) {
      return _Blokada(tekst: praca ? 'Łączenie z serwerem firmowym…' : serwerBlad ?? 'Brak połączenia z serwerem firmowym', onWyloguj: wyloguj, onOdswiez: praca ? null : _start);
    }
    final st = Sync.i.deviceStatus;
    if (st == 'lost' || st == 'blocked' || st == 'retired') {
      return _Blokada(tekst: 'Ten telefon został zablokowany przez administratora (status: $st). Skontaktuj się z Komendantem lub Adamem.', onWyloguj: wyloguj);
    }
    if (st == 'pending') {
      return _Blokada(
          tekst: 'Telefon zarejestrowany i czeka na akceptację Super Administratora w Konfiguracji serwera → Urządzenia.',
          onWyloguj: wyloguj,
          onOdswiez: () => Sync.i.heartbeat());
    }
    final rola = profil?['role'] as String?;
    if (profil != null && (profil!['is_active'] != true || rola == null || rola == 'brak')) {
      return _Blokada(tekst: 'Konto nieaktywne lub bez roli.', onWyloguj: wyloguj);
    }
    final programy = profil?['apps'];
    if (programy is List && !programy.contains('telefon')) {
      return _Blokada(tekst: 'To konto nie ma dostępu do aplikacji na telefon. Dostęp nadaje Super Administrator.', onWyloguj: wyloguj);
    }
    return HomePage(profil: profil ?? const {}, onWyloguj: wyloguj);
  }
}

class _Blokada extends StatelessWidget {
  const _Blokada({required this.tekst, required this.onWyloguj, this.onOdswiez});
  final String tekst;
  final VoidCallback onWyloguj;
  final VoidCallback? onOdswiez;
  @override
  Widget build(BuildContext context) => Scaffold(
      body: SafeArea(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Brand(),
                const SizedBox(height: 24),
                Text(tekst, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
                const SizedBox(height: 20),
                if (onOdswiez != null) ElevatedButton(onPressed: onOdswiez, child: const Text('Sprawdź ponownie')),
                TextButton(onPressed: onWyloguj, child: const Text('Wyloguj')),
              ]))));
}

// ---------------- pasek stanu połączenia ----------------
class StanPolaczenia extends StatelessWidget {
  const StanPolaczenia({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: Sync.i,
      builder: (_, __) {
        final s = Sync.i;
        final kolor = !s.online ? kRed : (s.queue.isNotEmpty ? kWarn : kOk);
        final t = '${s.online ? 'ONLINE' : 'OFFLINE'}'
            '${s.queue.isNotEmpty ? ' · ${s.queue.length} w kolejce' : ''}'
            ' · synchr. ${s.lastSync == null ? '—' : dataCzas(s.lastSync!)}';
        return Container(
            width: double.infinity,
            color: kolor.withOpacity(.18),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
            child: Row(children: [
              Icon(s.online ? Icons.cloud_done : Icons.cloud_off, size: 16, color: kolor),
              const SizedBox(width: 6),
              Expanded(child: Text(t, style: TextStyle(color: kolor, fontSize: 12, fontWeight: FontWeight.w700))),
              if (s.online && s.queue.isNotEmpty) GestureDetector(onTap: s.flush, child: const Icon(Icons.sync, size: 18)),
            ]));
      });
}

// ---------------- ekran główny ----------------
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.profil, required this.onWyloguj});
  final Map<String, dynamic> profil;
  final VoidCallback onWyloguj;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String? sluzbaId, posterunek;
  DateTime? sluzbaOd;
  RealtimeChannel? kanal;

  @override
  void initState() {
    super.initState();
    final c = Sync.i.cache['sluzba'];
    if (c is Map) {
      sluzbaId = c['id'];
      sluzbaOd = DateTime.tryParse(c['od'] ?? '');
      posterunek = c['posterunek'];
    }
    _pobierzSlowniki();
    kanal = Sync.i.db
        .channel('renger-tel-${Sync.i.uid}')
        .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'sk_notifications',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'recipient_id', value: Sync.i.uid!),
            callback: (p) {
              final r = p.newRecord;
              final pilne = ['sos', 'alarm'].contains(r['kind']);
              alarmDzwiek(mocny: pilne);
              if (mounted) toast(context, '🔔 ${r['title']}: ${r['body'] ?? ''}', color: pilne ? kRed : kPanel);
            })
        .subscribe();
  }

  @override
  void dispose() {
    if (kanal != null) Sync.i.db.removeChannel(kanal!);
    super.dispose();
  }

  /// Dane potrzebne offline: trasy i punkty, kategorie, awizacje na dziś, procedury.
  Future<void> _pobierzSlowniki() async {
    if (!Sync.i.online) return;
    final db = Sync.i.db;
    try {
      await Sync.i.putCache('posterunki', await db.rpc('sk_my_posts'));
      await Sync.i.putCache('trasy', await db.from('sk_routes').select('id,name,max_duration_min').eq('is_active', true).order('name'));
      await Sync.i.putCache('punkty', await db.from('sk_route_points').select('route_id,seq,sk_checkpoints(id,tag_uid,name)').order('seq'));
      await Sync.i.putCache('wszystkie_punkty', await db.from('sk_checkpoints').select('id,tag_uid,name').eq('is_active', true));
      await Sync.i.putCache('kategorie', await db.from('sk_event_categories').select('id,name,module').eq('module', 'incydent').eq('is_active', true).order('sort_order'));
      final teraz = DateTime.now().toUtc().toIso8601String();
      await Sync.i.putCache('awizacje', await db.from('sk_awizacje').select('id,kind,company,plates,valid_to,status').lte('valid_from', teraz).gte('valid_to', teraz).inFilter('status', ['oczekujaca', 'na_terenie']));
      await Sync.i.putCache('procedury', await db.from('sk_procedures').select('id,title,status,sk_procedure_versions(id,version,body,effective_from,published_at,pdf_path)').eq('status', 'opublikowana').order('title'));
      await Sync.i.flush();
    } catch (_) {}
  }

  Future<void> sluzba() async {
    if (sluzbaId == null) {
      // Posterunek z przydziału Komendanta; przy jednym wybiera się sam
      final lista = ((Sync.i.cache['posterunki'] ?? []) as List).map((e) => Map<String, dynamic>.from(e)).toList();
      Map<String, dynamic>? p = lista.length == 1 ? lista.first : null;
      if (lista.length > 1) {
        p = await showModalBottomSheet<Map<String, dynamic>>(
            context: context,
            backgroundColor: kPanel,
            builder: (c) => SafeArea(
                    child: ListView(shrinkWrap: true, children: [
                  const ListTile(title: Text('Na którym posterunku zaczynasz?', style: TextStyle(fontWeight: FontWeight.w800))),
                  for (final x in lista) ListTile(leading: const Icon(Icons.location_on, color: kAcc), title: Text(x['post'] ?? ''), subtitle: Text(x['site'] ?? ''), onTap: () => Navigator.pop(c, x)),
                ])));
        if (p == null || !mounted) return;
      }
      posterunek = p == null ? null : '${p['site']} · ${p['post']}';
      final id = uuid4();
      await Sync.i.insert('sk_duties', {'id': id, 'client_uuid': uuid4(), 'user_id': Sync.i.uid, 'post_id': p?['post_id'], 'started_at': DateTime.now().toUtc().toIso8601String()});
      sluzbaId = id;
      sluzbaOd = DateTime.now();
      await Sync.i.putCache('sluzba', {'id': id, 'od': sluzbaOd!.toIso8601String(), 'posterunek': posterunek});
      await _pobierzSlowniki();
      if (mounted) toast(context, 'Rozpoczęto służbę ${hhmm(sluzbaOd!)}');
    } else {
      if (!await potwierdz(context, 'Zakończenie służby', 'Zakończyć służbę? Niewysłane dane zostaną wysłane po połączeniu.', tak: 'Zakończ')) return;
      await Sync.i.rpcQueued('sk_end_duty', {'p_duty': sluzbaId});
      sluzbaId = null;
      sluzbaOd = null;
      posterunek = null;
      await Sync.i.putCache('sluzba', null);
      if (mounted) toast(context, 'Służba zakończona');
    }
    setState(() {});
  }

  Widget kafel(IconData ik, String t, Widget Function() strona, {Color kolor = kPanel}) => InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => strona())),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
              color: kolor, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF2A313B)), boxShadow: const [BoxShadow(color: Colors.black54, offset: Offset(0, 4), blurRadius: 8)]),
          padding: const EdgeInsets.all(14),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(ik, size: 34, color: kolor == kPanel ? kAcc : Colors.white), const SizedBox(height: 8), Text(t, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final imie = ((widget.profil['full_name'] as String?) ?? '').split(' ').first;
    return Scaffold(
      appBar: AppBar(backgroundColor: kPanel, title: const Text('RENGER NFC Patrol'), actions: [
        IconButton(onPressed: () async {
          await _pobierzSlowniki();
          await Sync.i.heartbeat();
          if (mounted) toast(context, 'Odświeżono');
        }, icon: const Icon(Icons.sync)),
        IconButton(onPressed: widget.onWyloguj, icon: const Icon(Icons.logout)),
      ]),
      body: Column(children: [
        const StanPolaczenia(),
        Expanded(
            child: ListView(padding: const EdgeInsets.all(14), children: [
          const Brand(),
          const SizedBox(height: 8),
          Text(imie.isEmpty ? 'Witaj!' : 'Witaj, $imie!', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 12),
          ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: sluzbaId == null ? kOk : kWarn),
              onPressed: sluzba,
              icon: Icon(sluzbaId == null ? Icons.play_arrow : Icons.stop),
              label: Text(sluzbaId == null ? 'ROZPOCZNIJ SŁUŻBĘ' : 'ZAKOŃCZ SŁUŻBĘ (od ${hhmm(sluzbaOd ?? DateTime.now())})')),
          if (sluzbaId != null && posterunek != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(posterunek!, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
          const SizedBox(height: 14),
          GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.25, children: [
            kafel(Icons.nfc, 'Patrol NFC', () => PatrolPage(sluzbaId: sluzbaId)),
            kafel(Icons.directions_car, 'Kontrola pojazdu (ANPR)', () => const AnprPage()),
            kafel(Icons.local_shipping, 'Kontrola paki', () => const PakaPage()),
            kafel(Icons.report, 'Zgłoszenie / incydent', () => const IncydentPage()),
            kafel(Icons.assignment, 'Polecenia', () => const PoleceniaPage()),
            kafel(Icons.menu_book, 'Procedury', () => const ProceduryPage()),
            kafel(Icons.chat, 'Łączność z ochroną', () => const LacznoscPage()),
            kafel(Icons.history, 'Historia patroli', () => const HistoriaPage()),
            kafel(Icons.sos, 'SOS', () => const SosPage(), kolor: kRed),
          ]),
          const SizedBox(height: 12),
          AnimatedBuilder(
              animation: Sync.i,
              builder: (_, __) => Sync.i.lastError == null ? const SizedBox() : Text('Ostatni błąd zapisu: ${Sync.i.lastError}', style: const TextStyle(color: kWarn, fontSize: 12))),
        ])),
      ]),
    );
  }
}

// =====================================================================
// PATROL NFC
// =====================================================================
class PatrolPage extends StatefulWidget {
  const PatrolPage({super.key, this.sluzbaId});
  final String? sluzbaId;
  @override
  State<PatrolPage> createState() => _PatrolPageState();
}

class _PatrolPageState extends State<PatrolPage> {
  String? trasaId, patrolId;
  DateTime? start;
  List<Map<String, dynamic>> punkty = []; // {id, tag_uid, name, seq}
  final odczytane = <String, DateTime>{};
  bool nfcJest = false, sesja = false;
  String komunikat = 'Wybierz trasę i rozpocznij patrol';
  Color komKolor = kMuted;

  List<Map<String, dynamic>> get trasy => ((Sync.i.cache['trasy'] ?? []) as List).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  @override
  void initState() {
    super.initState();
    final p = Sync.i.cache['patrol'];
    if (p is Map) {
      patrolId = p['id'];
      trasaId = p['route_id'];
      start = DateTime.tryParse(p['start'] ?? '');
      (p['odczyty'] as Map? ?? {}).forEach((k, v) => odczytane[k] = DateTime.parse(v));
      _ladujPunkty();
      _start();
    }
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _ladujPunkty() {
    punkty = ((Sync.i.cache['punkty'] ?? []) as List)
        .cast<Map>()
        .where((e) => e['route_id'] == trasaId && e['sk_checkpoints'] != null)
        .map((e) => {...Map<String, dynamic>.from(e['sk_checkpoints']), 'seq': e['seq']})
        .toList();
  }

  Future<void> _zapiszStan() => Sync.i.putCache('patrol', patrolId == null
      ? null
      : {'id': patrolId, 'route_id': trasaId, 'start': start!.toIso8601String(), 'odczyty': odczytane.map((k, v) => MapEntry(k, v.toIso8601String()))});

  Future<void> rozpocznij() async {
    if (trasaId == null) return toast(context, 'Wybierz trasę');
    patrolId = uuid4();
    start = DateTime.now();
    odczytane.clear();
    _ladujPunkty();
    await Sync.i.insert('sk_patrols', {
      'id': patrolId, 'client_uuid': uuid4(), 'route_id': trasaId, 'duty_id': widget.sluzbaId, 'user_id': Sync.i.uid,
      'started_at': start!.toUtc().toIso8601String(),
    });
    await _zapiszStan();
    setState(() => komunikat = 'Przyłóż telefon do punktu NFC');
    _start();
  }

  Future<void> _start() async {
    if (sesja) return;
    var ok = false;
    try {
      ok = await NfcManager.instance.checkAvailability() == NfcAvailability.enabled;
    } catch (_) {}
    if (!mounted) return;
    setState(() => nfcJest = ok);
    if (!ok) return;
    sesja = true;
    try {
      NfcManager.instance.startSession(
          pollingOptions: {NfcPollingOption.iso14443, NfcPollingOption.iso15693, NfcPollingOption.iso18092},
          onDiscovered: (NfcTag tag) async {
            final uid = _uid(tag);
            if (uid != null && mounted) _odczyt(uid);
          });
    } catch (_) {
      sesja = false;
    }
  }

  Future<void> _stop() async {
    if (!sesja) return;
    sesja = false;
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {}
  }

  String? _uid(NfcTag tag) {
    final id = NfcTagAndroid.from(tag)?.id;
    if (id == null || id.isEmpty) return null;
    return id.map((b) => b.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
  }

  Future<void> _odczyt(String uid) async {
    if (patrolId == null) return;
    final wszystkie = ((Sync.i.cache['wszystkie_punkty'] ?? []) as List).cast<Map>();
    final pkt = wszystkie.cast<Map?>().firstWhere((p) => p!['tag_uid'] == uid, orElse: () => null);
    if (odczytane.containsKey(uid)) {
      setState(() {
        komunikat = 'Punkt już odczytany: ${pkt?['name'] ?? uid}';
        komKolor = kWarn;
      });
      return;
    }
    odczytane[uid] = DateTime.now();
    await _zapiszStan();
    await Sync.i.insert('sk_scans', {
      'patrol_id': patrolId, 'checkpoint_id': pkt?['id'], 'tag_uid': uid, 'scanned_at': DateTime.now().toUtc().toIso8601String(),
      'user_id': Sync.i.uid, 'offline': !Sync.i.online,
    });
    await HapticFeedback.mediumImpact();
    setState(() {
      komunikat = pkt == null ? 'Nieznany tag $uid – zapisano' : '✔ ${pkt['name']} (${hhmm(DateTime.now())})';
      komKolor = pkt == null ? kWarn : kOk;
    });
  }

  Future<void> zakoncz() async {
    final brak = punkty.where((p) => !odczytane.containsKey(p['tag_uid'])).toList();
    if (brak.isNotEmpty &&
        !await potwierdz(context, 'Pominięte punkty', 'Nie odczytano: ${brak.map((p) => p['name']).join(', ')}.\nZakończyć patrol mimo to? Komendant dostanie powiadomienie.', tak: 'Zakończ')) {
      return;
    }
    await Sync.i.rpcQueued('sk_finish_patrol', {'p_patrol': patrolId});
    await _stop();
    patrolId = null;
    await _zapiszStan();
    if (!mounted) return;
    toast(context, brak.isEmpty ? 'Patrol zakończony – wszystkie punkty' : 'Patrol zakończony – pominięto ${brak.length}', color: brak.isEmpty ? kOk : kWarn);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final postep = punkty.isEmpty ? 0.0 : punkty.where((p) => odczytane.containsKey(p['tag_uid'])).length / punkty.length;
    return Scaffold(
      appBar: AppBar(backgroundColor: kPanel, title: const Text('Patrol NFC')),
      body: Column(children: [
        const StanPolaczenia(),
        Expanded(
            child: ListView(padding: const EdgeInsets.all(14), children: [
          if (!nfcJest && patrolId != null) const Card(color: kRed, child: Padding(padding: EdgeInsets.all(12), child: Text('NFC wyłączone lub niedostępne – włącz NFC w ustawieniach telefonu.'))),
          if (patrolId == null) ...[
            DropdownButtonFormField<String>(
                value: trasaId,
                decoration: const InputDecoration(labelText: 'Trasa'),
                items: trasy.map((t) => DropdownMenuItem(value: t['id'] as String, child: Text(t['name'] as String))).toList(),
                onChanged: (v) => setState(() => trasaId = v)),
            if (trasy.isEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Brak tras w pamięci telefonu – połącz się z internetem i odśwież.', style: TextStyle(color: kWarn))),
            const SizedBox(height: 12),
            ElevatedButton.icon(onPressed: rozpocznij, icon: const Icon(Icons.play_arrow), label: const Text('ROZPOCZNIJ PATROL')),
          ] else ...[
            Text('Start: ${hhmm(start!)}', style: const TextStyle(color: kMuted)),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: postep, minHeight: 12, color: kOk, backgroundColor: kPanel),
            const SizedBox(height: 12),
            Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: komKolor.withOpacity(.15), borderRadius: BorderRadius.circular(12), border: Border.all(color: komKolor)),
                child: Text(komunikat, textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: komKolor == kMuted ? Colors.white : komKolor))),
            const SizedBox(height: 12),
            ...punkty.map((p) {
              final t = odczytane[p['tag_uid']];
              return ListTile(
                  leading: Icon(t != null ? Icons.check_circle : Icons.radio_button_unchecked, color: t != null ? kOk : kMuted),
                  title: Text('${p['seq']}. ${p['name']}'),
                  trailing: Text(t == null ? '—' : hhmm(t)));
            }),
            const SizedBox(height: 12),
            ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: kWarn), onPressed: zakoncz, icon: const Icon(Icons.flag), label: const Text('ZAKOŃCZ PATROL')),
          ],
        ])),
      ]),
    );
  }
}

class HistoriaPage extends StatelessWidget {
  const HistoriaPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(backgroundColor: kPanel, title: const Text('Historia patroli')),
      body: FutureBuilder(
          future: Sync.i.db.from('sk_patrols').select('started_at,finished_at,status,missed_points,sk_routes(name)').eq('user_id', Sync.i.uid!).order('started_at', ascending: false).limit(50),
          builder: (c, s) {
            if (s.hasError) return const Center(child: Text('Historia dostępna po połączeniu z internetem'));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final rows = (s.data as List).cast<Map>();
            if (rows.isEmpty) return const Center(child: Text('Brak patroli'));
            return ListView(
                children: rows.map((r) {
                  final st = DateTime.parse(r['started_at']).toLocal();
                  final brak = (r['missed_points'] as List? ?? []).map((m) => m['name']).join(', ');
                  return ListTile(
                      leading: Icon(r['status'] == 'zakonczony' ? Icons.check_circle : Icons.warning, color: r['status'] == 'zakonczony' ? kOk : kWarn),
                      title: Text('${dataCzas(st)} · ${r['sk_routes']?['name'] ?? ''}'),
                      subtitle: Text(brak.isEmpty ? r['status'] : 'Pominięte: $brak'));
                }).toList());
          }));
}

// =====================================================================
// ANPR – kontrola pojazdu
// =====================================================================
class AnprPage extends StatefulWidget {
  const AnprPage({super.key});
  @override
  State<AnprPage> createState() => _AnprPageState();
}

class _AnprPageState extends State<AnprPage> {
  final tablica = TextEditingController();
  String? zdjecie, ocr;
  bool? awizowany;
  Map<String, dynamic>? awizacja;
  bool praca = false;

  Future<void> zdjecieIOdczyt() async {
    final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
    if (x == null) return;
    setState(() {
      zdjecie = x.path;
      praca = true;
      awizowany = null;
    });
    ocr = await odczytajTablice(x.path);
    tablica.text = ocr ?? '';
    setState(() => praca = false);
    if (ocr == null && mounted) toast(context, 'Nie odczytano tablicy – wpisz ręcznie', color: kWarn);
    if (ocr != null) await sprawdz();
  }

  Future<void> sprawdz() async {
    final p = normPlate(tablica.text);
    if (p.length < 4) return toast(context, 'Wpisz numer rejestracyjny');
    setState(() => praca = true);
    Map<String, dynamic>? wynik;
    try {
      if (Sync.i.online) {
        final r = await Sync.i.db.rpc('sk_check_plate', params: {'p_plate': p}) as List;
        wynik = r.isEmpty ? null : Map<String, dynamic>.from(r.first);
      } else {
        throw const SocketException('offline');
      }
    } catch (_) {
      // Bez internetu: porównanie z awizacjami pobranymi na początku służby
      final lista = ((Sync.i.cache['awizacje'] ?? []) as List).cast<Map>();
      final a = lista.cast<Map?>().firstWhere((a) => (a!['plates'] as List? ?? []).contains(p), orElse: () => null);
      wynik = a == null ? null : {'kind': a['kind'], 'company': a['company'], 'valid_to': a['valid_to'], 'awizacja_id': a['id']};
    }
    setState(() {
      praca = false;
      awizowany = wynik != null;
      awizacja = wynik;
    });
    await alarmDzwiek(mocny: wynik == null);
  }

  Future<void> zapisz({required bool zeZdjeciem}) async {
    final p = normPlate(tablica.text);
    final row = <String, dynamic>{
      'client_uuid': uuid4(), 'plate': p, 'plate_ocr': ocr, 'direction': 'kontrola', 'user_id': Sync.i.uid,
      'at': DateTime.now().toUtc().toIso8601String(), 'photo_consent': zeZdjeciem,
    };
    if (zeZdjeciem && zdjecie != null) {
      final ok = await potwierdz(context, 'Wysłanie zdjęcia',
          'Zdjęcie pojazdu $p zostanie wysłane do ochrony i Komendanta. Czy decydujesz się wysłać zdjęcie?', tak: 'Wyślij zdjęcie');
      if (!ok) return;
      final path = '${Sync.i.uid}/pojazdy/${DateTime.now().millisecondsSinceEpoch}_$p.jpg';
      row['photo_path'] = path;
      await Sync.i.upload(zdjecie!, path, 'sk_vehicle_movements', row);
    } else {
      row['photo_consent'] = false;
      await Sync.i.insert('sk_vehicle_movements', row);
    }
    if (!mounted) return;
    toast(context, Sync.i.online ? 'Zapisano kontrolę $p' : 'Zapisano offline – wyślę po połączeniu', color: kOk);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(backgroundColor: kPanel, title: const Text('Kontrola pojazdu')),
        body: Column(children: [
          const StanPolaczenia(),
          Expanded(
              child: ListView(padding: const EdgeInsets.all(14), children: [
            ElevatedButton.icon(onPressed: praca ? null : zdjecieIOdczyt, icon: const Icon(Icons.camera_alt), label: const Text('ZRÓB ZDJĘCIE TABLICY')),
            if (zdjecie != null) Padding(padding: const EdgeInsets.only(top: 10), child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(zdjecie!), height: 180, fit: BoxFit.cover))),
            const SizedBox(height: 12),
            TextField(
                controller: tablica,
                textCapitalization: TextCapitalization.characters,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 3),
                decoration: const InputDecoration(labelText: 'Numer rejestracyjny (popraw, jeśli trzeba)')),
            const SizedBox(height: 10),
            ElevatedButton(onPressed: praca ? null : sprawdz, child: Text(praca ? 'Sprawdzanie…' : 'SPRAWDŹ AWIZACJĘ')),
            if (awizowany != null) ...[
              const SizedBox(height: 14),
              Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: (awizowany! ? kOk : kRed).withOpacity(.2), borderRadius: BorderRadius.circular(12), border: Border.all(color: awizowany! ? kOk : kRed, width: 3)),
                  child: Column(children: [
                    Text(awizowany! ? '✔ POJAZD AWIZOWANY' : '⚠ BRAK AWIZACJI', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: awizowany! ? kOk : kRed)),
                    if (awizacja != null) Text('${awizacja!['kind'] ?? ''} · ${awizacja!['company'] ?? ''}', textAlign: TextAlign.center),
                    if (!Sync.i.online) const Text('(sprawdzono offline – lista z początku służby)', style: TextStyle(color: kWarn, fontSize: 12)),
                  ])),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: () => zapisz(zeZdjeciem: false), child: const Text('ZAPISZ KONTROLĘ (bez zdjęcia)')),
              if (!awizowany! && zdjecie != null) ...[
                const SizedBox(height: 10),
                ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: kRed), onPressed: () => zapisz(zeZdjeciem: true), icon: const Icon(Icons.send), label: const Text('WYŚLIJ ZDJĘCIE POJAZDU')),
                const Text('Zdjęcie zostanie wysłane tylko po Twoim potwierdzeniu.', textAlign: TextAlign.center, style: TextStyle(color: kMuted, fontSize: 12)),
              ],
              const Text('Decyzja o wjeździe należy do ochrony.', textAlign: TextAlign.center, style: TextStyle(color: kMuted, fontSize: 12)),
            ],
          ])),
        ]),
      );
}

// =====================================================================
// ZGŁOSZENIE / INCYDENT
// =====================================================================
class IncydentPage extends StatefulWidget {
  const IncydentPage({super.key});
  @override
  State<IncydentPage> createState() => _IncydentPageState();
}

class _IncydentPageState extends State<IncydentPage> {
  final opis = TextEditingController(), miejsce = TextEditingController();
  String? kategoria, zdjecie;
  String priorytet = 'normalny';
  bool alarmPoz = false;

  List<Map> get kategorie => ((Sync.i.cache['kategorie'] ?? []) as List).cast<Map>();

  Future<void> wyslij() async {
    if (opis.text.trim().isEmpty) return toast(context, 'Wpisz opis');
    if (alarmPoz) {
      await Sync.i.insert('sk_fire_alarms', {
        'location': miejsce.text.trim().isEmpty ? 'nie podano' : miejsce.text.trim(), 'alarm_type': 'inny', 'description': opis.text.trim(),
        'reported_by': Sync.i.uid, 'occurred_at': DateTime.now().toUtc().toIso8601String(),
      });
    } else {
      final id = uuid4();
      await Sync.i.insert('sk_incidents', {
        'id': id, 'category_id': kategoria, 'priority': priorytet, 'location': miejsce.text.trim(), 'description': opis.text.trim(),
        'user_id': Sync.i.uid, 'occurred_at': DateTime.now().toUtc().toIso8601String(),
      });
      if (zdjecie != null) {
        final path = '${Sync.i.uid}/incydenty/$id.jpg';
        await Sync.i.upload(zdjecie!, path, 'sk_attachments', {'entity_type': 'incydent', 'entity_id': id, 'storage_path': path, 'mime_type': 'image/jpeg', 'uploaded_by': Sync.i.uid});
      }
    }
    if (!mounted) return;
    toast(context, 'Zgłoszenie zapisane${Sync.i.online ? '' : ' (offline)'}', color: kOk);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(backgroundColor: kPanel, title: const Text('Zgłoszenie')),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        SwitchListTile(value: alarmPoz, onChanged: (v) => setState(() => alarmPoz = v), title: const Text('To jest alarm pożarowy'), subtitle: const Text('Rejestracja i powiadomienie – bez sterowania instalacją SSP')),
        if (!alarmPoz) ...[
          DropdownButtonFormField<String>(
              value: kategoria,
              decoration: const InputDecoration(labelText: 'Kategoria'),
              items: kategorie.map((k) => DropdownMenuItem(value: k['id'] as String, child: Text(k['name'] as String))).toList(),
              onChanged: (v) => setState(() => kategoria = v)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
              value: priorytet,
              decoration: const InputDecoration(labelText: 'Priorytet'),
              items: const ['niski', 'normalny', 'wysoki', 'krytyczny'].map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
              onChanged: (v) => setState(() => priorytet = v ?? 'normalny')),
        ],
        const SizedBox(height: 10),
        TextField(controller: miejsce, decoration: InputDecoration(labelText: alarmPoz ? 'Lokalizacja / czujka / strefa' : 'Miejsce')),
        const SizedBox(height: 10),
        TextField(controller: opis, maxLines: 4, decoration: const InputDecoration(labelText: 'Opis')),
        const SizedBox(height: 10),
        if (!alarmPoz)
          OutlinedButton.icon(
              onPressed: () async {
                final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
                if (x != null) setState(() => zdjecie = x.path);
              },
              icon: const Icon(Icons.camera_alt),
              label: Text(zdjecie == null ? 'Dodaj zdjęcie (opcjonalnie)' : 'Zdjęcie dodane ✔')),
        const SizedBox(height: 14),
        ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: alarmPoz ? kRed : kAcc), onPressed: wyslij, child: Text(alarmPoz ? 'ZGŁOŚ ALARM POŻAROWY' : 'WYŚLIJ ZGŁOSZENIE')),
      ]));
}

// =====================================================================
// POLECENIA (odbiór, przyjęcie, realizacja, wykonanie)
// =====================================================================
class PoleceniaPage extends StatefulWidget {
  const PoleceniaPage({super.key});
  @override
  State<PoleceniaPage> createState() => _PoleceniaPageState();
}

class _PoleceniaPageState extends State<PoleceniaPage> {
  List<Map> lista = [];
  static const nast = {'wyslane': ['odebrane', 'Potwierdź odbiór'], 'odebrane': ['przyjete', 'Przyjmuję'], 'przyjete': ['w_realizacji', 'Rozpoczynam'],
    'w_realizacji': ['wykonane', 'Wykonane'], 'przeterminowane': ['wykonane', 'Wykonane']};

  @override
  void initState() {
    super.initState();
    lista = ((Sync.i.cache['polecenia'] ?? []) as List).cast<Map>();
    laduj();
  }

  Future<void> laduj() async {
    try {
      final r = await Sync.i.db.from('sk_commands').select().not('status', 'in', '(wykonane,anulowane)').order('created_at', ascending: false).limit(100);
      await Sync.i.putCache('polecenia', r);
      if (mounted) setState(() => lista = (r as List).cast<Map>());
    } catch (_) {}
  }

  Future<void> zmien(Map c, String na) async {
    String? uwagi;
    if (na == 'wykonane') {
      final t = TextEditingController();
      final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(title: const Text('Wykonanie polecenia'), content: TextField(controller: t, decoration: const InputDecoration(labelText: 'Uwagi (opcjonalnie)')), actions: [
                TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Anuluj')),
                ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Wykonane')),
              ]));
      if (ok != true) return;
      uwagi = t.text.trim().isEmpty ? null : t.text.trim();
    }
    await Sync.i.rpcQueued('sk_command_set_status', {'p_id': c['id'], 'p_status': na, 'p_note': uwagi, 'p_expected_version': c['row_version']});
    if (Sync.i.lastError != null && Sync.i.lastError!.contains('Konflikt') && mounted) toast(context, 'Polecenie zmieniono na innym urządzeniu – odświeżono', color: kWarn);
    await laduj();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(backgroundColor: kPanel, title: const Text('Polecenia')),
      body: RefreshIndicator(
          onRefresh: laduj,
          child: ListView(padding: const EdgeInsets.all(12), children: [
            if (lista.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Text('Brak otwartych poleceń', textAlign: TextAlign.center)),
            ...lista.map((c) {
              final n = nast[c['status']];
              final pilne = c['priority'] == 'wysoki' || c['priority'] == 'krytyczny';
              return Card(
                  color: kPanel,
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(c['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                          Text(c['priority'] ?? '', style: TextStyle(color: pilne ? kRed : kMuted)),
                        ]),
                        if ((c['body'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(c['body'])),
                        const SizedBox(height: 6),
                        Text('Status: ${c['status']}${c['due_at'] != null ? ' · termin ${dataCzas(DateTime.parse(c['due_at']).toLocal())}' : ''}',
                            style: TextStyle(color: c['status'] == 'przeterminowane' ? kRed : kMuted)),
                        if (n != null) Padding(padding: const EdgeInsets.only(top: 8), child: ElevatedButton(onPressed: () => zmien(c, n[0]), child: Text(n[1]))),
                      ])));
            }),
          ])));
}

// =====================================================================
// PROCEDURY (dostępne offline po pobraniu) + potwierdzenie zapoznania
// =====================================================================
class ProceduryPage extends StatelessWidget {
  const ProceduryPage({super.key});
  @override
  Widget build(BuildContext context) {
    final lista = ((Sync.i.cache['procedury'] ?? []) as List).cast<Map>();
    return Scaffold(
        appBar: AppBar(backgroundColor: kPanel, title: const Text('Procedury')),
        body: lista.isEmpty
            ? const Center(child: Text('Brak pobranych procedur – połącz się i odśwież ekran główny'))
            : ListView(
                children: lista.map((p) {
                final wersje = ((p['sk_procedure_versions'] ?? []) as List).cast<Map>().where((v) => v['published_at'] != null).toList()
                  ..sort((a, b) => (b['version'] as int).compareTo(a['version'] as int));
                final v = wersje.isEmpty ? null : wersje.first;
                return ListTile(
                    leading: const Icon(Icons.menu_book, color: kAcc),
                    title: Text(p['title'] ?? ''),
                    subtitle: Text(v == null ? '' : 'Wersja ${v['version']} · obowiązuje od ${v['effective_from']}'),
                    onTap: v == null
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => Scaffold(
                                    appBar: AppBar(backgroundColor: kPanel, title: Text(p['title'] ?? '')),
                                    body: ListView(padding: const EdgeInsets.all(16), children: [
                                      Text(v['body'] ?? 'Treść w pliku PDF – dostępna w programie Ochrona.', style: const TextStyle(fontSize: 16)),
                                      const SizedBox(height: 20),
                                      ElevatedButton(
                                          onPressed: () async {
                                            await Sync.i.insert('sk_procedure_acks', {'version_id': v['id'], 'user_id': Sync.i.uid});
                                            if (context.mounted) {
                                              toast(context, 'Potwierdzono zapoznanie', color: kOk);
                                              Navigator.pop(context);
                                            }
                                          },
                                          child: const Text('ZAPOZNAŁEM(-AM) SIĘ')),
                                    ])))));
              }).toList()));
  }
}

// =====================================================================
// ŁĄCZNOŚĆ Z OCHRONĄ
// =====================================================================
class LacznoscPage extends StatefulWidget {
  const LacznoscPage({super.key});
  @override
  State<LacznoscPage> createState() => _LacznoscPageState();
}

class _LacznoscPageState extends State<LacznoscPage> {
  final tekst = TextEditingController();
  List<Map> lista = [];
  RealtimeChannel? k;

  @override
  void initState() {
    super.initState();
    laduj();
    k = Sync.i.db.channel('renger-msg').onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'sk_messages', callback: (_) => laduj()).subscribe();
  }

  @override
  void dispose() {
    if (k != null) Sync.i.db.removeChannel(k!);
    super.dispose();
  }

  Future<void> laduj() async {
    try {
      final r = await Sync.i.db.from('sk_messages').select('body,at,sender_id').isFilter('recipient_id', null).order('at', ascending: false).limit(60);
      if (mounted) setState(() => lista = (r as List).cast<Map>());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(backgroundColor: kPanel, title: const Text('Łączność z ochroną')),
      body: Column(children: [
        const StanPolaczenia(),
        Expanded(
            child: ListView(
                reverse: true,
                padding: const EdgeInsets.all(10),
                children: lista.map((m) {
                  final moje = m['sender_id'] == Sync.i.uid;
                  return Align(
                      alignment: moje ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: moje ? kAcc.withOpacity(.25) : kPanel, borderRadius: BorderRadius.circular(10)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(m['body'] ?? ''), Text(dataCzas(DateTime.parse(m['at']).toLocal()), style: const TextStyle(color: kMuted, fontSize: 11))])));
                }).toList())),
        Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(child: TextField(controller: tekst, decoration: const InputDecoration(hintText: 'Wiadomość'))),
              IconButton(
                  onPressed: () async {
                    if (tekst.text.trim().isEmpty) return;
                    await Sync.i.insert('sk_messages', {'sender_id': Sync.i.uid, 'body': tekst.text.trim(), 'at': DateTime.now().toUtc().toIso8601String()});
                    tekst.clear();
                    await laduj();
                  },
                  icon: const Icon(Icons.send, color: kAcc)),
            ])),
      ]));
}

// =====================================================================
// SOS
// =====================================================================
class SosPage extends StatelessWidget {
  const SosPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(backgroundColor: kRed, title: const Text('SOS')),
      body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Wezwanie pomocy trafi natychmiast do ochrony, Komendanta i Adama.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16)),
            const SizedBox(height: 30),
            SizedBox(
                height: 160,
                child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: kRed, shape: const CircleBorder()),
                    onPressed: () async {
                      if (!await potwierdz(context, 'SOS', 'Wysłać wezwanie pomocy?', tak: 'WYŚLIJ SOS')) return;
                      await Sync.i.insert('sk_sos', {'user_id': Sync.i.uid, 'at': DateTime.now().toUtc().toIso8601String(), 'note': 'SOS z telefonu'});
                      await alarmDzwiek(mocny: true);
                      if (context.mounted) {
                        toast(context, Sync.i.online ? 'SOS wysłany' : 'BRAK INTERNETU – SOS w kolejce. Zadzwoń telefonicznie!', color: Sync.i.online ? kOk : kRed);
                      }
                    },
                    child: const Text('SOS', style: TextStyle(fontSize: 44, fontWeight: FontWeight.w900)))),
            const SizedBox(height: 20),
            const Text('Bez internetu SOS czeka w kolejce – wtedy zadzwoń do ochrony.', textAlign: TextAlign.center, style: TextStyle(color: kWarn)),
          ])));
}
