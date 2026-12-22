import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:renger_manager/most.dart';
import 'package:renger_manager/serwer.dart';

// Próba z prawdziwym serwerem RENGER (CI: serwer-windows/tests/start_dla_telefonu.sh). Bez pliku próby testy są pomijane.
void main() {
  final f = File('/tmp/proba.json');
  if (!f.existsSync()) {
    test('próba na żywo', () {}, skip: 'brak serwera próbnego');
    return;
  }
  final d = jsonDecode(f.readAsStringSync()) as Map;
  late SerwerFirmowy s;
  setUpAll(() async => s = await sprawdzSerwer('${d['adres']}'));

  test('telefon pokazuje ten sam kod co serwer', () => expect(s.kod, d['kod']));
  test('serwer odnajduje się w sieci', () async => expect(await szukajSerwerow(), isNotEmpty));
  test('ekran Managera przez most: logowanie, dane i powiadomienia na żywo', () async {
    s.zaufaj();
    final m = Most(s, (p) async => utf8.encode(p));
    await m.start(port: 0);
    Future<(int, dynamic)> post(String p, Object o, String token) async {
      final q = await HttpClient().postUrl(Uri.parse('${m.adres}$p'));
      q.headers.contentType = ContentType.json;
      q.headers.set('apikey', s.klucz);
      q.headers.set('authorization', 'Bearer $token');
      q.add(utf8.encode(jsonEncode(o)));
      final r = await q.close();
      return (r.statusCode, jsonDecode(await r.transform(utf8.decoder).join()));
    }

    final (kod, l) = await post('/auth/v1/token?grant_type=password', {'email': pelnyLogin('Adam'), 'password': 'Dobre-haslo-77'}, s.klucz);
    expect(kod, 200);
    final (k2, w) = await post('/rest/v1/rpc/sk_whoami', {}, l['access_token'] as String);
    expect(k2, 200);
    expect(w['role'], 'komendant');
    final ws = await WebSocket.connect('${m.adres.replaceFirst('http', 'ws')}/realtime/v1/websocket?apikey=${s.klucz}&vsn=1.0.0');
    ws.add(jsonEncode({'topic': 'phoenix', 'event': 'heartbeat', 'payload': {}, 'ref': '1'}));
    final o = jsonDecode(await ws.first.timeout(const Duration(seconds: 10)) as String) as Map;
    expect(o['event'], 'phx_reply');
    await m.stop();
  });
}
