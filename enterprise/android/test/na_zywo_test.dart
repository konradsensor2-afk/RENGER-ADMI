import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:renger_nfc_patrol/most.dart';
import 'package:renger_nfc_patrol/serwer.dart';
import 'package:supabase/supabase.dart';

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
  test('inny certyfikat jest odrzucany', () async {
    SerwerFirmowy(s.host, s.port, base64Encode(List.filled(32, 7)), s.klucz, s.nazwa).zaufaj();
    await expectLater(HttpClient().getUrl(Uri.parse('${s.url}/renger/info')).then((r) => r.close()), throwsA(isA<HandshakeException>()));
  });
  test('logowanie loginem, dane i powiadomienia na żywo', () async {
    s.zaufaj();
    final m = Most(s, (_) async => throw const FileSystemException('brak'));
    await m.start(port: 0);
    final c = SupabaseClient(m.adres, s.klucz, authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit));
    await expectLater(c.auth.signInWithPassword(email: pelnyLogin('patrol1'), password: 'zle-haslo-11'), throwsA(isA<AuthException>()));
    await c.auth.signInWithPassword(email: pelnyLogin('patrol1'), password: 'Dobre-haslo-77');
    final w = await c.rpc('sk_whoami');
    expect(w['is_active'], true);
    expect(w['role'], 'patrol');
    var stan = '', przyszlo = false;
    c.channel('proba').onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'sk_messages', callback: (_) => przyszlo = true).subscribe((x, _) => stan = x.name);
    for (var i = 0; i < 50 && stan != 'subscribed'; i++) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
    expect(stan, 'subscribed');
    await Future.delayed(const Duration(seconds: 1));
    await c.from('sk_messages').insert({'body': 'próba', 'sender_id': c.auth.currentUser!.id});
    for (var i = 0; i < 40 && !przyszlo; i++) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
    expect(przyszlo, true, reason: 'wiadomość nie dotarła na żywo');
    await c.dispose();
    await m.stop();
  });
}
