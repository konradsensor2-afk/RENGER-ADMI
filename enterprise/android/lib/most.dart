// Most między aplikacją a serwerem firmowym (Manager i NFC Patrol). Dane idą na serwer po HTTPS z porównanym certyfikatem.
// Powiadomienia na żywo muszą iść tędy: systemowy WebSocket.connect ma własnego klienta i nie zna naszego certyfikatu.
// Nasłuchuje tylko w telefonie (127.0.0.1). Hasła i sesje sprawdza serwer – most niczego nie dopuszcza sam.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'serwer.dart';

typedef CzytajPlik = Future<List<int>> Function(String sciezka);

/// Serwer odpowiada w protokole 1.0.0 (obiekt), nowsza biblioteka telefonu czeka na 2.0.0 (lista).
dynamic naV2(dynamic d) {
  if (d is! String) return d;
  final m = jsonDecode(d);
  return m is Map ? jsonEncode([m['join_ref'], m['ref'], m['topic'], m['event'], m['payload']]) : d;
}

class Most {
  Most(this.serwer, this.czytaj, {this.zrywaj = false});

  /// true: przy braku serwera połączenie jest zrywane, więc aplikacja widzi zwykły brak sieci i trzyma wpisy w kolejce.
  final bool zrywaj;
  final SerwerFirmowy serwer;
  final CzytajPlik czytaj;
  HttpServer? _http;
  final _klient = HttpClient()..autoUncompress = false;
  int get port => _http!.port;
  String get adres => 'http://127.0.0.1:$port';

  Future<void> start({int port = 47820}) async {
    try {
      _http = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    } on SocketException {
      _http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }
    _http!.listen((r) => _obsluz(r).catchError((Object e) async {
          try {
            if (zrywaj) return (await r.response.detachSocket(writeHeaders: false)).destroy();
            r.response.statusCode = HttpStatus.badGateway;
            r.response.headers.contentType = ContentType.json;
            r.response.write(jsonEncode({'message': 'Failed to fetch: brak połączenia z serwerem firmy', 'error': 'Brak połączenia z serwerem firmy'}));
            await r.response.close();
          } catch (_) {}
        }));
  }

  Future<void> stop() async {
    await _http?.close(force: true);
    _klient.close(force: true);
  }

  static const _typy = {'html': 'text/html; charset=utf-8', 'js': 'text/javascript; charset=utf-8'};

  Future<void> _obsluz(HttpRequest r) async {
    // obrona przed stronami z internetu udającymi adres lokalny
    if (r.headers.value('host') != '127.0.0.1:$port') {
      r.response.statusCode = HttpStatus.forbidden;
      return r.response.close();
    }
    final p = r.uri.path;
    if (p.startsWith('/realtime/v1/websocket') && WebSocketTransformer.isUpgradeRequest(r)) return _naZywo(r);
    if (RegExp(r'^/(auth|rest|storage|functions)/v1/').hasMatch(p)) return _przekaz(r);
    if (p == '/renger/zyje') {
      // czy serwer firmy odpowiada – sam zasięg Wi-Fi w telefonie o tym nie mówi
      try {
        final o = await (await _klient.getUrl(Uri.parse('${serwer.url}/renger/info')).timeout(const Duration(seconds: 4))).close().timeout(const Duration(seconds: 4));
        await o.drain<void>();
        r.response.statusCode = o.statusCode == 200 ? HttpStatus.noContent : HttpStatus.serviceUnavailable;
      } catch (_) {
        r.response.statusCode = HttpStatus.serviceUnavailable;
      }
      return r.response.close();
    }
    if (r.method != 'GET') {
      r.response.statusCode = HttpStatus.methodNotAllowed;
      return r.response.close();
    }
    final plik = p == '/' ? 'operacje/index.html' : p.substring(1);
    r.response.headers.set('cache-control', 'no-store');
    if (plik == 'admin-studio/config.js') {
      r.response.headers.contentType = ContentType.parse(_typy['js']!);
      r.response.write('window.RengerTelefon = { otworz: (u, n) => Telefon.postMessage(JSON.stringify({ co: "otworz", url: u, nazwa: n || "" })), zapisz: (n, t) => Telefon.postMessage(JSON.stringify({ co: "zapisz", nazwa: n, tekst: t })), serwer: () => Telefon.postMessage(JSON.stringify({ co: "serwer" })) };\n'
          '(() => { let ok = true; Object.defineProperty(navigator, "onLine", { get: () => ok, configurable: true }); const spr = async () => { let n = false; try { n = (await fetch("/renger/zyje", { cache: "no-store" })).ok; } catch (_) {} if (n !== ok) { ok = n; dispatchEvent(new Event(n ? "online" : "offline")); } }; setInterval(spr, 5000); document.addEventListener("visibilitychange", () => { if (!document.hidden) spr(); }); spr(); })();\n'
          'window.RENGER_CONFIG = ${jsonEncode({'supabaseUrl': adres, 'supabasePublishableKey': serwer.klucz, 'serwer': {'rodzaj': 'telefon', 'nazwa': serwer.nazwa, 'url': adres}})};');
      return r.response.close();
    }
    final typ = _typy[plik.split('.').last];
    if (typ == null || !RegExp(r'^(operacje|admin-studio|vendor)/[a-z0-9.-]+$').hasMatch(plik)) {
      r.response.statusCode = HttpStatus.notFound;
      return r.response.close();
    }
    final List<int> d;
    try {
      d = await czytaj(plik);
    } catch (_) {
      r.response.statusCode = HttpStatus.notFound;
      return r.response.close();
    }
    r.response.headers.contentType = ContentType.parse(typ);
    r.response.add(d);
    return r.response.close();
  }

  Future<void> _przekaz(HttpRequest r) async {
    final cel = Uri(scheme: 'https', host: serwer.host, port: serwer.port, path: r.uri.path, query: r.uri.hasQuery ? r.uri.query : null);
    final q = await _klient.openUrl(r.method, cel);
    q.followRedirects = false;
    r.headers.forEach((n, w) {
      if (!const {'host', 'connection', 'origin', 'referer', 'accept-encoding', 'content-length', 'transfer-encoding'}.contains(n)) q.headers.set(n, w);
    });
    if (r.contentLength >= 0) q.contentLength = r.contentLength;
    await q.addStream(r);
    final o = await q.close();
    r.response.statusCode = o.statusCode;
    o.headers.forEach((n, w) {
      if (!const {'connection', 'transfer-encoding', 'content-length', 'keep-alive'}.contains(n) && !n.startsWith('access-control-')) r.response.headers.set(n, w);
    });
    if (o.contentLength >= 0) r.response.contentLength = o.contentLength;
    await r.response.addStream(o);
    await r.response.close();
  }

  Future<void> _naZywo(HttpRequest r) async {
    final dalej = await WebSocket.connect('wss://${serwer.host}:${serwer.port}${r.uri.path}?${r.uri.query}', customClient: _klient).timeout(const Duration(seconds: 15));
    final tu = await WebSocketTransformer.upgrade(r);
    void koniec(WebSocket a, WebSocket b, dynamic Function(dynamic) zmien) => a.listen((d) => b.add(zmien(d)), onDone: () => b.close(), onError: (_) => b.close(), cancelOnError: true);
    koniec(tu, dalej, (d) => d);
    koniec(dalej, tu, r.uri.queryParameters['vsn'] == '2.0.0' ? naV2 : (d) => d);
  }
}
