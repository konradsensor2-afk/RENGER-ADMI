import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:renger_nfc_patrol/serwer.dart';
import 'package:supabase/supabase.dart';

void main() => test('diagnoza', () async {
      final s = await sprawdzSerwer('127.0.0.1');
      s.zaufaj();
      final u = 'wss://${s.host}:${s.port}/realtime/v1/websocket?apikey=${s.klucz}&vsn=1.0.0';
      for (final k in [null, HttpClient()]) {
        try {
          final w = await WebSocket.connect(u, customClient: k).timeout(const Duration(seconds: 8));
          print('DIAG klient=${k != null} polaczono ${w.readyState}');
          await w.close();
        } catch (e, st) {
          print('DIAG klient=${k != null} BLAD $e\n${st.toString().split('\n').take(12).join('\n')}');
        }
      }
      final c = SupabaseClient(s.url, s.klucz, authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit));
      print('DIAG adres ${c.realtime.endPointURL}');
      c.realtime.onError((e) => print('DIAG realtime $e'));
      c.realtime.onMessage((m) => print('DIAG wiadomosc $m'));
      await c.auth.signInWithPassword(email: pelnyLogin('patrol1'), password: 'Dobre-haslo-77');
      c.channel('p').onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'sk_commands', callback: (_) {}).subscribe((x, e) => print('DIAG kanal $x $e'));
      await Future.delayed(const Duration(seconds: 12));
      await c.dispose();
    });
