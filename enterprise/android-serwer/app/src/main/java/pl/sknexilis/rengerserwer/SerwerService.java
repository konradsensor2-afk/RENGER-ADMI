package pl.sknexilis.rengerserwer;

import android.app.*;
import android.content.*;
import android.content.pm.ServiceInfo;
import android.net.wifi.WifiManager;
import android.os.*;
import android.system.Os;
import java.net.*;
import java.util.*;
import org.json.JSONArray;
import org.json.JSONObject;

/** Serwer RENGER w tle: osobny proces z Node, stałe powiadomienie, blokada uśpienia procesora i Wi-Fi. */
public class SerwerService extends Service {
  static final String STOP = "pl.sknexilis.rengerserwer.STOP", KANAL = "serwer";
  private static boolean dziala = false;
  private final Handler h = new Handler(Looper.getMainLooper());
  private PowerManager.WakeLock cpu; private WifiManager.WifiLock wifi; private WifiManager.MulticastLock multi; private String ostatnie = "";
  static native int uruchomNode(String[] args, String dziennik);

  static void uruchom(Context c) { c.startForegroundService(new Intent(c, SerwerService.class)); }
  @Override public IBinder onBind(Intent i) { return null; }

  @Override public int onStartCommand(Intent i, int flags, int id) {
    pokaz("Uruchamiam serwer…");
    if (i != null && STOP.equals(i.getAction())) { zatrzymaj(); return START_NOT_STICKY; }
    if (dziala) return START_STICKY; dziala = true;
    PowerManager pm = getSystemService(PowerManager.class); cpu = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "renger:serwer"); cpu.setReferenceCounted(false); cpu.acquire();
    WifiManager w = (WifiManager) getApplicationContext().getSystemService(WIFI_SERVICE);
    if (w != null) { wifi = w.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "renger:serwer"); wifi.setReferenceCounted(false); wifi.acquire(); multi = w.createMulticastLock("renger:serwer"); multi.setReferenceCounted(false); multi.acquire(); }
    Pliki.dziala(this).delete(); Pliki.stop(this).delete(); siec(); h.postDelayed(this::puls, 2000);
    new Thread(null, this::praca, "node", 8L << 20).start(); return START_STICKY;
  }
  private void praca() {
    try {
      Pliki.rozpakujSilnik(this); if (Pliki.dziennik(this).length() > 2_000_000) Pliki.dziennik(this).delete();
      Os.setenv("RENGER_KLUCZ", Pliki.klucz(this), true); Os.setenv("HOME", getFilesDir().getPath(), true); Os.setenv("TMPDIR", getCacheDir().getPath(), true);
      System.loadLibrary("node"); System.loadLibrary("renger");
      String wersja = getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
      int kod = uruchomNode(new String[] { "node", Pliki.silnik(this).getPath() + "/start.cjs", getFilesDir().getPath(), wersja }, Pliki.dziennik(this).getPath());
      if (Pliki.dziala(this).length() == 0) blad("Silnik zakończył pracę (kod " + kod + ")");
    } catch (Throwable e) { blad(String.valueOf(e.getMessage())); }
    android.os.Process.killProcess(android.os.Process.myPid());
  }
  private void blad(String t) { try { Pliki.pisz(Pliki.dziala(this), new JSONObject().put("blad", "Serwer nie uruchomił się: " + t).toString()); } catch (Exception ignored) {} }

  /** Co kilka sekund: aktualne adresy telefonu dla serwera i treść powiadomienia. */
  private void puls() {
    siec(); String t = "Uruchamiam serwer…";
    try { JSONObject d = new JSONObject(Pliki.czytaj(Pliki.dziala(this))); JSONArray a = new JSONArray(Pliki.czytaj(Pliki.adresy(this))); t = d.has("blad") ? d.getString("blad") : a.length() == 0 ? "Działa, ale telefon nie ma sieci Wi-Fi" : "Działa · adres " + a.getString(0); } catch (Exception ignored) {}
    if (!t.equals(ostatnie)) { ostatnie = t; pokaz(t); } h.postDelayed(this::puls, 5000);
  }
  private void siec() {
    List<String> wl = new ArrayList<>(), inne = new ArrayList<>();
    try { for (NetworkInterface n : Collections.list(NetworkInterface.getNetworkInterfaces())) { if (!n.isUp() || n.isLoopback()) continue; String nz = n.getName();
        for (InetAddress a : Collections.list(n.getInetAddresses())) if (a instanceof Inet4Address && !a.isLinkLocalAddress()) { if (nz.startsWith("wlan") || nz.startsWith("ap") || nz.startsWith("eth") || nz.startsWith("swlan")) wl.add(a.getHostAddress()); else inne.add(a.getHostAddress()); } } } catch (Exception ignored) {}
    // adres z sieci komórkowej lub VPN nie nadaje się dla innych urządzeń – pokazujemy tylko Wi-Fi, hotspot i kabel
    try { String s = new JSONArray(wl).toString(); if (!s.equals(Pliki.czytaj(Pliki.adresy(this)))) Pliki.pisz(Pliki.adresy(this), s); } catch (Exception ignored) {}
  }
  private void zatrzymaj() {
    try { Pliki.pisz(Pliki.wylaczony(this), "1"); Pliki.pisz(Pliki.stop(this), "1"); } catch (Exception ignored) {}
    pokaz("Zatrzymuję serwer…"); Runnable koniec = () -> { Pliki.dziala(this).delete(); stopForeground(STOP_FOREGROUND_REMOVE); stopSelf(); android.os.Process.killProcess(android.os.Process.myPid()); };
    new Thread(() -> { for (int i = 0; i < 100 && dziala && Pliki.stop(this).exists(); i++) SystemClock.sleep(200); h.post(koniec); }).start();
  }
  private void pokaz(String t) {
    NotificationManager nm = getSystemService(NotificationManager.class); nm.createNotificationChannel(new NotificationChannel(KANAL, "Serwer RENGER", NotificationManager.IMPORTANCE_LOW));
    PendingIntent otworz = PendingIntent.getActivity(this, 0, new Intent(this, MainActivity.class), PendingIntent.FLAG_IMMUTABLE), stop = PendingIntent.getService(this, 1, new Intent(this, SerwerService.class).setAction(STOP), PendingIntent.FLAG_IMMUTABLE);
    Notification n = new Notification.Builder(this, KANAL).setSmallIcon(android.R.drawable.stat_sys_upload_done).setContentTitle("RENGER Serwer").setContentText(t).setOngoing(true).setOnlyAlertOnce(true).setContentIntent(otworz).addAction(new Notification.Action.Builder(null, "Zatrzymaj serwer", stop).build()).build();
    if (Build.VERSION.SDK_INT >= 34) startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE); else startForeground(1, n);
  }
  @Override public void onDestroy() { h.removeCallbacksAndMessages(null); if (cpu != null) cpu.release(); if (wifi != null) wifi.release(); if (multi != null) multi.release(); super.onDestroy(); }
}
