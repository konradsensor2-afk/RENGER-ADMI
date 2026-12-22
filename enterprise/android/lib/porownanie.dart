// RENGER RC 1.4: porównanie dwóch zdjęć paki w telefonie (bez internetu).
// 1) dopasowanie ujęcia (przesunięcie, skala), 2) wyrównanie światła, 3) porównanie małych pól obrazu.
// Program tylko wskazuje miejsca do sprawdzenia – o wyniku decyduje pracownik.
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

const _w = 320, _h = 240, _b = 20;

class Strefa {
  const Strefa(this.x, this.y, this.w, this.h);
  final double x, y, w, h; // ułamki 0..1 zdjęcia z wjazdu
  Map<String, dynamic> toJson() => {'x': _r(x), 'y': _r(y), 'w': _r(w), 'h': _r(h)};
  static double _r(double v) => (v * 1000).round() / 1000;
}

class WynikPorownania {
  const WynikPorownania(this.dopasowanie, this.strefy, this.ok);
  final double dopasowanie;
  final List<Strefa> strefy;
  final bool ok; // false = ujęcia zbyt różne, wynik niewiarygodny
  Map<String, dynamic> toJson() => {'ok': ok, 'match': (dopasowanie * 100).round() / 100, 'zones': strefy.map((s) => s.toJson()).toList()};
}

/// Zmniejsza zdjęcie z aparatu, ustawia je prosto i zapisuje jako JPEG (bez metadanych, np. lokalizacji).
Uint8List przygotujZdjecie(Uint8List dane) {
  final o = img.decodeImage(dane);
  if (o == null) throw const FormatException('Nieczytelne zdjęcie');
  var p = img.bakeOrientation(o);
  if (max(p.width, p.height) > 1600) p = p.width >= p.height ? img.copyResize(p, width: 1600, interpolation: img.Interpolation.average) : img.copyResize(p, height: 1600, interpolation: img.Interpolation.average);
  p.exif = img.ExifData();
  return img.encodeJpg(p, quality: 85);
}

WynikPorownania porownajPliki(List<Uint8List> dane) {
  final a = img.decodeImage(dane[0]), b = img.decodeImage(dane[1]);
  if (a == null || b == null) return const WynikPorownania(0, [], false);
  final x = img.bakeOrientation(a), y = img.bakeOrientation(b);
  if ((x.width > x.height) != (y.width > y.height)) return const WynikPorownania(0, [], false); // pion / poziom
  return porownaj(x, y);
}

class _Obraz {
  _Obraz(img.Image i)
      : kan = List.generate(3, (_) => Float64List(_w * _h)),
        szary = Float64List(_w * _h) {
    final m = img.copyResize(i, width: _w, height: _h, interpolation: img.Interpolation.average);
    for (var y = 0; y < _h; y++) {
      for (var x = 0; x < _w; x++) {
        final p = m.getPixel(x, y), k = y * _w + x;
        kan[0][k] = p.r.toDouble();
        kan[1][k] = p.g.toDouble();
        kan[2][k] = p.b.toDouble();
        szary[k] = .299 * p.r + .587 * p.g + .114 * p.b;
      }
    }
  }
  final List<Float64List> kan;
  final Float64List szary;
}

Float64List _rozmyj(Float64List a, int r) {
  final t = Float64List(a.length), o = Float64List(a.length), n = 2 * r + 1;
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      var s = 0.0;
      for (var i = -r; i <= r; i++) {
        s += a[y * _w + (x + i).clamp(0, _w - 1)];
      }
      t[y * _w + x] = s / n;
    }
  }
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      var s = 0.0;
      for (var i = -r; i <= r; i++) {
        s += t[(y + i).clamp(0, _h - 1) * _w + x];
      }
      o[y * _w + x] = s / n;
    }
  }
  return o;
}

Float64List _szczegoly(Float64List g) {
  final a = _rozmyj(g, 1), b = _rozmyj(g, 12);
  return Float64List.fromList(List.generate(g.length, (i) => a[i] - b[i]));
}

/// Podobieństwo -1..1 obrazu [a] i przesuniętego/skalowanego [b]
double _zgodnosc(Float64List a, Float64List b, int w, int h, double s, int dx, int dy, int krok) {
  var n = 0, all = 0;
  double sa = 0, sb = 0, saa = 0, sbb = 0, sab = 0;
  for (var y = 0; y < h; y += krok) {
    final yy = ((y - h / 2) * s + h / 2 + dy).round();
    for (var x = 0; x < w; x += krok) {
      all++;
      final xx = ((x - w / 2) * s + w / 2 + dx).round();
      if (yy < 0 || yy >= h || xx < 0 || xx >= w) continue;
      final p = a[y * w + x], q = b[yy * w + xx];
      n++;
      sa += p;
      sb += q;
      saa += p * p;
      sbb += q * q;
      sab += p * q;
    }
  }
  if (n < all * .6) return -2;
  final d = sqrt(max(0, saa - sa * sa / n) * max(0, sbb - sb * sb / n));
  return d > 1e-3 ? (sab - sa * sb / n) / d : 0;
}

double _mediana(List<double> v) {
  if (v.isEmpty) return 1;
  v.sort();
  return v[v.length ~/ 2];
}

WynikPorownania porownaj(img.Image wjazd, img.Image wyjazd) {
  final e = _Obraz(wjazd), o = _Obraz(wyjazd);
  final he = _szczegoly(e.szary), ho = _szczegoly(o.szary);
  Float64List maly(Float64List a) {
    final m = Float64List(80 * 60);
    for (var y = 0; y < _h; y++) {
      for (var x = 0; x < _w; x++) {
        m[(y ~/ 4) * 80 + x ~/ 4] += a[y * _w + x] / 16;
      }
    }
    return m;
  }

  // dopasowanie ujęcia: zgrubnie, potem dokładnie
  final se = maly(he), so = maly(ho);
  var q0 = -3.0, s0 = 1.0;
  var dx0 = 0, dy0 = 0;
  for (final s in const [.88, .92, .96, 1.0, 1.04, 1.08, 1.12]) {
    for (var dy = -9; dy <= 9; dy++) {
      for (var dx = -11; dx <= 11; dx++) {
        final q = _zgodnosc(se, so, 80, 60, s, dx, dy, 1);
        if (q > q0) {
          q0 = q;
          s0 = s;
          dx0 = dx;
          dy0 = dy;
        }
      }
    }
  }
  var q1 = -3.0, s1 = s0;
  var dx1 = dx0 * 4, dy1 = dy0 * 4;
  for (final s in [s0 - .02, s0, s0 + .02]) {
    for (var dy = dy0 * 4 - 4; dy <= dy0 * 4 + 4; dy += 2) {
      for (var dx = dx0 * 4 - 4; dx <= dx0 * 4 + 4; dx += 2) {
        final q = _zgodnosc(he, ho, _w, _h, s, dx, dy, 2);
        if (q > q1) {
          q1 = q;
          s1 = s;
          dx1 = dx;
          dy1 = dy;
        }
      }
    }
  }
  if (q1 < .3) return WynikPorownania(max(0, q1), const [], false);

  final maska = Uint8List(_w * _h), hd = Float64List(_w * _h);
  final kd = List.generate(3, (_) => Float64List(_w * _h));
  for (var y = 0; y < _h; y++) {
    final yy = ((y - _h / 2) * s1 + _h / 2 + dy1).round();
    for (var x = 0; x < _w; x++) {
      final xx = ((x - _w / 2) * s1 + _w / 2 + dx1).round();
      if (yy < 0 || yy >= _h || xx < 0 || xx >= _w) continue;
      final k = y * _w + x, z = yy * _w + xx;
      maska[k] = 1;
      hd[k] = ho[z];
      for (var c = 0; c < 3; c++) {
        kd[c][k] = o.kan[c][z];
      }
    }
  }
  // światło i barwa
  for (var c = 0; c < 3; c++) {
    final a = <double>[], b = <double>[];
    for (var k = 0; k < _w * _h; k += 3) {
      if (maska[k] == 1) {
        a.add(e.kan[c][k]);
        b.add(kd[c][k]);
      }
    }
    final g = _mediana(a) / max(1, _mediana(b));
    for (var k = 0; k < _w * _h; k++) {
      kd[c][k] *= g;
    }
  }

  const gx = _w ~/ _b, gy = _h ~/ _b;
  final ocena = Float64List(gx * gy);
  double srednia(Float64List a, int x0, int y0) {
    var s = 0.0;
    for (var y = 0; y < _b; y++) {
      for (var x = 0; x < _b; x++) {
        s += a[(y0 + y) * _w + x0 + x];
      }
    }
    return s / (_b * _b);
  }

  double odch(Float64List a, int x0, int y0) {
    final m = srednia(a, x0, y0);
    var s = 0.0;
    for (var y = 0; y < _b; y++) {
      for (var x = 0; x < _b; x++) {
        final d = a[(y0 + y) * _w + x0 + x] - m;
        s += d * d;
      }
    }
    return sqrt(s / (_b * _b));
  }

  for (var by = 0; by < gy; by++) {
    for (var bx = 0; bx < gx; bx++) {
      final x0 = bx * _b, y0 = by * _b;
      var m = 0;
      for (var y = 0; y < _b; y++) {
        for (var x = 0; x < _b; x++) {
          m += maska[(y0 + y) * _w + x0 + x];
        }
      }
      if (m < _b * _b * .9) continue;
      final ma = srednia(he, x0, y0), sa = odch(he, x0, y0), ce = [for (final k in e.kan) srednia(k, x0, y0)];
      var naj = -1.0, barwa = 1e9;
      for (var oy = -6; oy <= 6; oy += 2) {
        for (var ox = -6; ox <= 6; ox += 2) {
          final xx = x0 + ox, yy = y0 + oy;
          if (xx < 0 || yy < 0 || xx + _b > _w || yy + _b > _h) continue;
          final mb = srednia(hd, xx, yy), sb = odch(hd, xx, yy);
          var s = 0.0;
          for (var y = 0; y < _b; y++) {
            for (var x = 0; x < _b; x++) {
              s += (he[(y0 + y) * _w + x0 + x] - ma) * (hd[(yy + y) * _w + xx + x] - mb);
            }
          }
          naj = max(naj, sa * sb > 1e-6 ? s / (_b * _b) / (sa * sb) : 0);
          final d = [for (var c = 0; c < 3; c++) (ce[c] - srednia(kd[c], xx, yy)).abs()];
          barwa = min(barwa, (d[0] + d[1] + d[2]) / 3 * .4 + (d.reduce(max) - d.reduce(min)) * .9);
        }
      }
      final faktura = ((max(sa, odch(hd, x0, y0)) - 5) / 10).clamp(0.0, 1.0);
      ocena[by * gx + bx] = max(faktura * ((.75 - naj) / .55).clamp(0.0, 1.0), ((barwa - 14) / 28).clamp(0.0, 1.0));
    }
  }

  // łączenie sąsiednich pól w strefy
  final strefy = <Strefa>[];
  final byl = List.filled(gx * gy, false);
  for (var i = 0; i < gx * gy; i++) {
    if (byl[i] || ocena[i] <= .5) continue;
    final stos = [i];
    byl[i] = true;
    var x1 = gx, y1 = gy, x2 = 0, y2 = 0, n = 0;
    var mx = 0.0;
    while (stos.isNotEmpty) {
      final k = stos.removeLast(), x = k % gx, y = k ~/ gx;
      n++;
      mx = max(mx, ocena[k]);
      x1 = min(x1, x);
      y1 = min(y1, y);
      x2 = max(x2, x);
      y2 = max(y2, y);
      for (var a = -1; a <= 1; a++) {
        for (var b = -1; b <= 1; b++) {
          final nx = x + a, ny = y + b;
          if (nx < 0 || ny < 0 || nx >= gx || ny >= gy) continue;
          final z = ny * gx + nx;
          if (!byl[z] && ocena[z] > .5) {
            byl[z] = true;
            stos.add(z);
          }
        }
      }
    }
    if (n >= 2 || mx > .85) strefy.add(Strefa(x1 / gx, y1 / gy, (x2 - x1 + 1) / gx, (y2 - y1 + 1) / gy));
  }
  return WynikPorownania(q1, strefy, true);
}
