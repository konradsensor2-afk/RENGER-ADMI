import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:renger_nfc_patrol/porownanie.dart';

/// Symulowana paka: deski, burty, skrzynie i beczka.
img.Image paka({bool beczka = true, int bx = 560, int by = 300, bool dodatkowy = false, double swiatlo = 1, int dx = 0, int dy = 0}) {
  final s = img.Image(width: 800, height: 600), r = Random(7);
  img.fill(s, color: img.ColorRgb8(120, 118, 112));
  img.fillRect(s, x1: 0, y1: 0, x2: 800, y2: 130, color: img.ColorRgb8(150, 165, 180));
  img.fillRect(s, x1: 0, y1: 130, x2: 800, y2: 170, color: img.ColorRgb8(70, 72, 78));
  for (var x = 40; x < 800; x += 60) {
    img.drawLine(s, x1: x, y1: 170, x2: x + (x - 400) ~/ 8, y2: 600, color: img.ColorRgb8(85, 83, 78), thickness: 4);
  }
  void skrzynia(int x, int y, int w, int h, int cr, int cg, int cb) {
    img.fillRect(s, x1: x, y1: y, x2: x + w, y2: y + h, color: img.ColorRgb8(cr, cg, cb));
    img.drawRect(s, x1: x, y1: y, x2: x + w, y2: y + h, color: img.ColorRgb8(cr ~/ 3, cg ~/ 3, cb ~/ 3), thickness: 4);
    img.fillRect(s, x1: x + w ~/ 4, y1: y + h ~/ 5, x2: x + w ~/ 2, y2: y + h ~/ 3, color: img.ColorRgb8(225, 225, 220));
  }

  skrzynia(100, 270, 170, 150, 60, 120, 170);
  skrzynia(320, 250, 150, 120, 160, 100, 60);
  skrzynia(280, 430, 200, 110, 90, 140, 120);
  if (beczka) {
    img.fillCircle(s, x: bx + 60, y: by + 60, radius: 62, color: img.ColorRgb8(170, 40, 40));
    img.fillCircle(s, x: bx + 60, y: by + 60, radius: 36, color: img.ColorRgb8(90, 20, 20));
  }
  if (dodatkowy) img.fillRect(s, x1: 540, y1: 460, x2: 640, y2: 540, color: img.ColorRgb8(25, 25, 25));
  final o = img.Image(width: 800, height: 600);
  for (final p in o) {
    final q = s.getPixel((p.x + dx).clamp(0, 799), (p.y + dy).clamp(0, 599)), n = r.nextInt(9) - 4;
    p.setRgb((q.r * swiatlo + n).clamp(0, 255), (q.g * swiatlo + n).clamp(0, 255), (q.b * swiatlo + n).clamp(0, 255));
  }
  return o;
}

bool trafia(WynikPorownania w, double x, double y) => w.strefy.any((s) => x >= s.x - .04 && x <= s.x + s.w + .04 && y >= s.y - .04 && y <= s.y + s.h + .04);

void main() {
  test('ta sama paka, ciemniej i z innego miejsca – brak różnic', () {
    final w = porownaj(paka(), paka(swiatlo: .75, dx: 18, dy: -12));
    expect(w.ok, true);
    expect(w.strefy, isEmpty, reason: '${w.toJson()}');
  });
  test('brak beczki na wyjeździe', () {
    final w = porownaj(paka(), paka(beczka: false, swiatlo: .85, dx: -12, dy: 8));
    expect(trafia(w, 620 / 800, 360 / 600), true, reason: '${w.toJson()}');
  });
  test('przesunięta beczka', () => expect(trafia(porownaj(paka(), paka(bx: 640, by: 420)), 620 / 800, 360 / 600), true));
  test('dodatkowy ciemny przedmiot', () {
    final w = porownaj(paka(), paka(dodatkowy: true, dx: 8));
    expect(trafia(w, 590 / 800, 500 / 600), true, reason: '${w.toJson()}');
  });
  test('zupełnie inne ujęcie – wynik niewiarygodny, a nie „zgodne”', () {
    final inne = img.Image(width: 800, height: 600);
    final r = Random(1);
    for (var i = 0; i < 60; i++) {
      img.fillCircle(inne, x: r.nextInt(800), y: r.nextInt(600), radius: 20 + r.nextInt(60), color: img.ColorRgb8(r.nextInt(255), r.nextInt(255), r.nextInt(255)));
    }
    expect(porownaj(paka(), inne).ok, false);
  });
  test('zdjęcie pion / poziom i uszkodzony plik', () {
    final a = img.encodeJpg(paka()), b = img.encodeJpg(img.copyRotate(paka(), angle: 90));
    expect(porownajPliki([a, b]).ok, false);
    expect(img.decodeImage(przygotujZdjecie(a))!.width, 800);
  });
}
