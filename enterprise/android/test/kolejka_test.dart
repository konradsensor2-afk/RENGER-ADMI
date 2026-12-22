import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:renger_nfc_patrol/main.dart';
import 'package:renger_nfc_patrol/most.dart';
import 'package:renger_nfc_patrol/serwer.dart';
import 'package:supabase/supabase.dart';

void main() {
  test('wpis znika z kolejki tylko po wyraźnym odrzuceniu', () {
    for (final k in ['42501', '23514', 'P0001', 'PGRST204']) {
      expect(odrzuconyNaStale(PostgrestException(message: 'x', code: k)), true, reason: k);
    }
    expect(odrzuconyNaStale(Exception('Zapis pliku: za duży plik (HTTP 413)')), true);
    expect(odrzuconyNaStale(Exception('Zapis pliku: błąd (HTTP 503)')), false);
    for (final e in [
      const PostgrestException(message: 'x', code: '502'),
      const PostgrestException(message: 'x', code: 'PGRST301'),
      const PostgrestException(message: 'x', code: '57P01'),
      const HandshakeException('zmieniony certyfikat'),
      TimeoutException('x'),
    ]) {
      expect(odrzuconyNaStale(e), false, reason: '$e');
    }
  });
  test('brak serwera: aplikacja widzi brak sieci, a nie odpowiedź', () async {
    final m = Most(const SerwerFirmowy('127.0.0.1', 9, 'AAAA', 'k', 'Zakład'), (_) async => [], zrywaj: true);
    await m.start(port: 0);
    final c = SupabaseClient(m.adres, 'k', authOptions: const AuthClientOptions(autoRefreshToken: false));
    Object? blad;
    try {
      await c.from('sk_scans').upsert({'a': 1});
    } catch (e) {
      blad = e;
    }
    expect('$blad', contains('ClientException'));
    await c.dispose();
    await m.stop();
  });
}
