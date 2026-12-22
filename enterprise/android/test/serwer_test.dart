import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:renger_nfc_patrol/serwer.dart';

void main() {
  // wartości policzone programem na Windows (serwer-windows/src/siec.mjs)
  test('kod serwera taki sam jak na Windows', () => expect(kodSerwera(base64Decode('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8=')), 'HSBL-ACNA-CJAA'));
  test('login bez e-maila', () => expect([pelnyLogin(' Łukasz Żak '), pelnyLogin('a@b.pl'), krotkiLogin('adam@renger.local')], ['lukasz.zak@renger.local', 'a@b.pl', 'adam']));
  test('adres serwera', () {
    expect(celSerwera('192.168.1.20'), ('192.168.1.20', 47816));
    expect(celSerwera('https://serwer:5000/x'), ('serwer', 5000));
    expect(() => celSerwera('zły adres'), throwsA(isA<BladSerwera>()));
  });
}
