// RENGER RC 1.6: łączenie telefonu z serwerem firmowym na zwykłym Windows (wspólne dla NFC Patrol i Managera).
// Serwer ma własny certyfikat. Telefon ufa tylko temu, którego kod osoba porównała z kodem w Konfiguracji serwera.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kPortSieci = 47816, kPortSzukania = 47815;
const _alfabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// Kod serwera: 12 znaków z odcisku certyfikatu (tak samo liczy program na Windows).
String kodSerwera(List<int> odcisk) {
  var n = BigInt.zero;
  for (final b in odcisk.take(8)) {
    n = (n << 8) | BigInt.from(b);
  }
  final s = StringBuffer();
  for (var i = 0; i < 12; i++) {
    if (i > 0 && i % 4 == 0) s.write('-');
    s.write(_alfabet[(n & BigInt.from(31)).toInt()]);
    n >>= 5;
  }
  return s.toString();
}

/// Login bez e-maila: na serwerze jako login@renger.local, na ekranie samo „login”.
String pelnyLogin(String v) {
  v = v.trim().toLowerCase();
  if (v.isEmpty || v.contains('@')) return v;
  const z = {'ą': 'a', 'ć': 'c', 'ę': 'e', 'ł': 'l', 'ń': 'n', 'ó': 'o', 'ś': 's', 'ź': 'z', 'ż': 'z'};
  return '${v.split('').map((c) => z[c] ?? c).join().replaceAll(RegExp(r'\s+'), '.')}@renger.local';
}

String krotkiLogin(String v) => v.replaceAll('@renger.local', '');

class SerwerFirmowy {
  const SerwerFirmowy(this.host, this.port, this.odcisk, this.klucz, this.nazwa);
  final String host, odcisk, klucz, nazwa;
  final int port;
  String get url => 'https://$host:$port';
  String get kod => kodSerwera(base64Decode(odcisk));
  Map<String, dynamic> toJson() => {'host': host, 'port': port, 'odcisk': odcisk, 'klucz': klucz, 'nazwa': nazwa};
  static SerwerFirmowy? z(String? s) {
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map;
      return SerwerFirmowy(j['host'], j['port'], j['odcisk'], j['klucz'], j['nazwa']);
    } catch (_) {
      return null;
    }
  }

  static Future<SerwerFirmowy?> wczytaj() async => z((await SharedPreferences.getInstance()).getString('serwer_firmowy'));
  Future<void> zapisz() async => (await SharedPreferences.getInstance()).setString('serwer_firmowy', jsonEncode(toJson()));
  static Future<void> usun() async {
    zaufany = null;
    await (await SharedPreferences.getInstance()).remove('serwer_firmowy');
  }

  /// Od tej chwili każde połączenie aplikacji (także powiadomienia na żywo) uznaje certyfikat tylko tego serwera.
  void zaufaj() {
    zaufany = this;
    HttpOverrides.global = _zasady;
  }

  static SerwerFirmowy? zaufany;
  static final _zasady = _Zaufanie();
}

class _Zaufanie extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => super.createHttpClient(context)
    ..connectionTimeout = const Duration(seconds: 15)
    ..badCertificateCallback = (c, host, port) {
      final s = SerwerFirmowy.zaufany;
      return s != null && host == s.host && port == s.port && base64Encode(sha256.convert(c.der).bytes) == s.odcisk;
    };
}

class BladSerwera implements Exception {
  BladSerwera(this.tekst);
  final String tekst;
  @override
  String toString() => tekst;
}

/// „192.168.1.20” albo „192.168.1.20:47816”
(String, int) celSerwera(String adres) {
  final m = RegExp(r'^([a-z0-9.-]+)(?::(\d{2,5}))?$').firstMatch(adres.trim().toLowerCase().replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'/.*$'), ''));
  if (m == null) throw BladSerwera('Wpisz adres serwera, np. 192.168.1.20');
  return (m[1]!, int.tryParse(m[2] ?? '') ?? kPortSieci);
}

/// Odczytuje certyfikat i nazwę serwera. Zapisujemy go dopiero po porównaniu kodu przez osobę.
Future<SerwerFirmowy> sprawdzSerwer(String adres) async {
  final (host, port) = celSerwera(adres);
  String? odcisk;
  final k = HttpClient()
    ..connectionTimeout = const Duration(seconds: 7)
    ..badCertificateCallback = (c, _, __) {
      odcisk = base64Encode(sha256.convert(c.der).bytes);
      return true; // tylko do odczytania certyfikatu i nazwy, bez wysyłania loginu
    };
  try {
    final r = await (await k.getUrl(Uri.parse('https://$host:$port/renger/info'))).close().timeout(const Duration(seconds: 8));
    final j = jsonDecode(await r.transform(utf8.decoder).join()) as Map;
    if (j['renger'] != 1 || odcisk == null) throw BladSerwera('Pod tym adresem nie ma serwera RENGER');
    return SerwerFirmowy(host, port, odcisk!, j['klucz'].toString(), j['nazwa'].toString());
  } on BladSerwera {
    rethrow;
  } on FormatException {
    throw BladSerwera('Pod tym adresem nie ma serwera RENGER');
  } catch (_) {
    throw BladSerwera('Nie można połączyć się z serwerem. Telefon musi być w sieci Wi-Fi firmy, a komputer z serwerem włączony.');
  } finally {
    k.close(force: true);
  }
}

/// Szuka serwerów w tej samej sieci Wi-Fi.
Future<Map<String, String>> szukajSerwerow() async {
  final w = <String, String>{};
  RawDatagramSocket? s;
  try {
    s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    s.broadcastEnabled = true;
    final gniazdo = s;
    gniazdo.listen((e) {
      if (e != RawSocketEvent.read) return;
      final d = gniazdo.receive();
      if (d == null) return;
      try {
        final j = jsonDecode(utf8.decode(d.data)) as Map;
        if (j['renger'] == 1) w['${d.address.address}${j['port'] == kPortSieci ? '' : ':${j['port']}'}'] = j['nazwa'].toString();
      } catch (_) {}
    });
    final cele = {'255.255.255.255'};
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in i.addresses) {
        cele.add('${a.address.split('.').take(3).join('.')}.255');
      }
    }
    for (var n = 0; n < 2; n++) {
      for (final c in cele) {
        try {
          s.send(utf8.encode('RENGER?1'), InternetAddress(c), kPortSzukania);
        } catch (_) {}
      }
      await Future.delayed(const Duration(milliseconds: 1100));
    }
  } catch (_) {}
  s?.close();
  return w;
}

/// Ekran wyboru serwera. Po porównaniu kodu wywołuje [gotowe].
class PolaczSerwerPage extends StatefulWidget {
  const PolaczSerwerPage({super.key, required this.naglowek, required this.gotowe, this.chmura});
  final Widget naglowek;
  final Future<void> Function(SerwerFirmowy) gotowe;
  final VoidCallback? chmura;
  @override
  State<PolaczSerwerPage> createState() => _PolaczSerwerPageState();
}

class _PolaczSerwerPageState extends State<PolaczSerwerPage> {
  final adres = TextEditingController();
  Map<String, String>? znalezione;
  SerwerFirmowy? doPotwierdzenia;
  bool praca = false;
  String? blad;

  @override
  void initState() {
    super.initState();
    szukaj();
  }

  Future<void> szukaj() async {
    setState(() => znalezione = null);
    final z = await szukajSerwerow();
    if (mounted) setState(() => znalezione = z);
  }

  Future<void> sprawdz(String a) async {
    setState(() {
      praca = true;
      blad = null;
    });
    try {
      doPotwierdzenia = await sprawdzSerwer(a);
    } catch (e) {
      blad = '$e';
    }
    if (mounted) setState(() => praca = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = doPotwierdzenia;
    const muted = TextStyle(color: Color(0xFF8D98A6));
    return Scaffold(
        body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(20), children: [
      const SizedBox(height: 24),
      widget.naglowek,
      const SizedBox(height: 24),
      if (p != null) ...[
        Text('Czy kod się zgadza?', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text('Serwer „${p.nazwa}” (${p.host}) ma kod:'),
        Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: FittedBox(child: Text(p.kod, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: 3)))),
        const Text('Ten sam kod pokazuje Konfiguracja serwera na komputerze z serwerem. Jeśli jest inny, nie łącz się i zgłoś to administratorowi.', style: muted),
        const SizedBox(height: 18),
        ElevatedButton(
            onPressed: praca
                ? null
                : () async {
                    setState(() => praca = true);
                    try {
                      await p.zapisz();
                      p.zaufaj();
                      await widget.gotowe(p);
                    } catch (e) {
                      if (mounted) setState(() => blad = '$e');
                    }
                    if (mounted) setState(() => praca = false);
                  },
            child: Text(praca ? 'Łączę…' : 'Kod jest taki sam – połącz')),
        TextButton(onPressed: praca ? null : () => setState(() => doPotwierdzenia = null), child: const Text('Wróć')),
      ] else ...[
        Text('Połącz z serwerem firmy', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 10),
        if (znalezione == null) const Row(children: [SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 12), Expanded(child: Text('Szukam serwera w tej sieci Wi-Fi…'))]),
        if (znalezione != null && znalezione!.isEmpty) const Text('Nie znalazłem serwera. Połącz telefon z Wi-Fi firmy albo wpisz adres z Konfiguracji serwera.', style: muted),
        for (final e in (znalezione ?? const <String, String>{}).entries)
          Card(child: ListTile(title: Text(e.value, style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text(e.key), trailing: const Icon(Icons.chevron_right), onTap: praca ? null : () => sprawdz(e.key))),
        const SizedBox(height: 16),
        TextField(controller: adres, keyboardType: TextInputType.url, autocorrect: false, onSubmitted: sprawdz, decoration: const InputDecoration(labelText: 'Adres serwera', hintText: '192.168.1.20')),
        const SizedBox(height: 12),
        ElevatedButton(onPressed: praca ? null : () => sprawdz(adres.text), child: Text(praca ? 'Łączę…' : 'Sprawdź adres')),
        TextButton(onPressed: praca ? null : szukaj, child: const Text('Szukaj ponownie')),
        if (widget.chmura != null) TextButton(onPressed: praca ? null : widget.chmura, child: const Text('Użyj konta CCTVG (internet)')),
      ],
      if (blad != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(blad!, style: const TextStyle(color: Color(0xFFFF6B6B)))),
    ])));
  }
}
