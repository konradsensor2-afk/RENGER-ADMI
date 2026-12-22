import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:renger_manager/most.dart';
import 'package:renger_manager/serwer.dart';

void main() {
  late Most most;
  setUpAll(() async {
    most = Most(const SerwerFirmowy('127.0.0.1', 9, 'AAAA', 'klucz-publiczny', 'Zakład'), (p) async => utf8.encode('plik:$p'));
    await most.start(port: 0);
  });
  tearDownAll(() => most.stop());
  Future<(int, String)> get(String p, {String? host}) async {
    final q = await HttpClient().getUrl(Uri.parse('${most.adres}$p'));
    if (host != null) q.headers.set('host', host);
    final r = await q.close();
    return (r.statusCode, await r.transform(utf8.decoder).join());
  }

  test('podaje ekran Managera i konfigurację z kluczem publicznym', () async {
    expect(await get('/operacje/index.html'), (200, 'plik:operacje/index.html'));
    final (s, t) = await get('/admin-studio/config.js');
    expect(s, 200);
    expect(t, contains('klucz-publiczny'));
  });
  test('nie wypuszcza poza pliki aplikacji', () async => expect((await get('/operacje/..%2f..%2fsekret.js')).$1, 404));
  test('odrzuca obcy adres', () async => expect((await get('/operacje/index.html', host: 'zla.strona')).$1, 403));
  test('brak serwera: czytelny błąd zamiast zawieszenia', () async {
    final (s, t) = await get('/rest/v1/sk_profiles');
    expect(s, 502);
    expect(t, contains('brak połączenia'));
  });
}
