package pl.sknexilis.rengerserwer;

import android.annotation.SuppressLint;
import android.app.*;
import android.content.*;
import android.content.pm.ApplicationInfo;
import android.graphics.Color;
import android.net.Uri;
import android.os.*;
import android.provider.OpenableColumns;
import android.provider.Settings;
import android.view.*;
import android.webkit.*;
import android.widget.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import org.json.*;

/** Okno Konfiguracji serwera. Ekrany są te same co w programie Windows i działają tylko z serwerem w tym telefonie. */
public class MainActivity extends Activity {
  private static final String STRONA = "file:///android_asset/web/admin-studio/index.html";
  private final Handler h = new Handler(Looper.getMainLooper());
  private WebView web; private LinearLayout czekaj; private TextView napis; private Button ponow; private JSONObject serwer; private boolean widoczne; private int czekaId; private byte[] doZapisu; private File plikDoZapisu;

  @SuppressLint("SetJavaScriptEnabled") @Override protected void onCreate(Bundle b) {
    super.onCreate(b); FrameLayout r = new FrameLayout(this); r.setFitsSystemWindows(true); r.setBackgroundColor(0xff0d0f12);
    web = new WebView(this); web.setBackgroundColor(0xff0d0f12); WebSettings s = web.getSettings(); s.setJavaScriptEnabled(true); s.setDomStorageEnabled(true); s.setAllowContentAccess(false); s.setAllowFileAccess(true); s.setSupportMultipleWindows(false);
    if ((getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0) WebView.setWebContentsDebuggingEnabled(true);
    web.setWebChromeClient(new WebChromeClient()); web.addJavascriptInterface(new Most(), "RengerAndroid");
    web.setWebViewClient(new WebViewClient() { @Override public boolean shouldOverrideUrlLoading(WebView w, WebResourceRequest q) { String u = q.getUrl().toString(); if (u.startsWith("file:///android_asset/web/")) return false; if (u.startsWith("https://")) try { startActivity(new Intent(Intent.ACTION_VIEW, q.getUrl())); } catch (ActivityNotFoundException ignored) {} return true; }
      @Override public boolean onRenderProcessGone(WebView w, RenderProcessGoneDetail d) { recreate(); return true; } });
    czekaj = new LinearLayout(this); czekaj.setOrientation(LinearLayout.VERTICAL); czekaj.setGravity(Gravity.CENTER); czekaj.setPadding(60, 0, 60, 0); czekaj.setBackgroundColor(0xff0d0f12);
    napis = new TextView(this); napis.setTextColor(0xffe9edf2); napis.setTextSize(19); napis.setGravity(Gravity.CENTER); ponow = new Button(this); ponow.setText("Uruchom serwer"); ponow.setTextColor(Color.WHITE); ponow.getBackground().setTint(0xffff5a1f); ponow.setOnClickListener(v -> start());
    LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2); lp.topMargin = 40; czekaj.addView(napis); czekaj.addView(ponow, lp); r.addView(web, new FrameLayout.LayoutParams(-1, -1)); r.addView(czekaj, new FrameLayout.LayoutParams(-1, -1)); setContentView(r);
    if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != 0) requestPermissions(new String[] { android.Manifest.permission.POST_NOTIFICATIONS }, 1); else bateria();
    start();
  }
  @Override public void onRequestPermissionsResult(int k, String[] p, int[] w) { bateria(); }
  /** Bez tej zgody Android usypia serwer po zgaszeniu ekranu. Pytamy raz, potem przypomina ekran Konfiguracji. */
  @SuppressLint("BatteryLife") private void bateria() { if (bezUsypiania() || getPreferences(0).getBoolean("bateria", false)) return; getPreferences(0).edit().putBoolean("bateria", true).apply(); prosOBaterie(); }
  @SuppressLint("BatteryLife") private void prosOBaterie() { try { startActivity(new Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:" + getPackageName()))); } catch (ActivityNotFoundException e) { try { startActivity(new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)); } catch (ActivityNotFoundException ignored) {} } }
  private boolean bezUsypiania() { return getSystemService(PowerManager.class).isIgnoringBatteryOptimizations(getPackageName()); }

  private void start() { Pliki.wylaczony(this).delete(); widoczne = false; napis("Uruchamiam serwer RENGER…\nZa pierwszym razem może to potrwać minutę.", false); SerwerService.uruchom(this); h.removeCallbacksAndMessages(null); h.postDelayed(() -> sprawdzaj(SystemClock.elapsedRealtime()), 700); }
  private void napis(String t, boolean guzik) { czekaj.setVisibility(View.VISIBLE); napis.setText(t); ponow.setVisibility(guzik ? View.VISIBLE : View.GONE); }
  private void sprawdzaj(long od) { new Thread(() -> {
      JSONObject d = null; try { d = new JSONObject(Pliki.czytaj(Pliki.dziala(this))); } catch (Exception ignored) {} final JSONObject x = d; final boolean ok = d != null && d.has("port") && odpowiada(d.optInt("port"));
      h.post(() -> { if (isDestroyed()) return;
        if (x != null && x.has("blad")) { napis(x.optString("blad"), true); return; }
        if (ok) { boolean nowy = serwer == null || serwer.optInt("port") != x.optInt("port") || !serwer.optString("klucz").equals(x.optString("klucz")); serwer = x; if (!widoczne) { widoczne = true; czekaj.setVisibility(View.GONE); if (nowy || web.getUrl() == null) zaladuj(); } }
        else if (widoczne) { widoczne = false; serwer = null; napis("Serwer jest zatrzymany.\nInne urządzenia nie mają teraz połączenia.", true); return; }
        else if (SystemClock.elapsedRealtime() - od > 150000) { napis("Serwer nie odpowiada. Spróbuj jeszcze raz.", true); return; }
        h.postDelayed(() -> sprawdzaj(widoczne ? SystemClock.elapsedRealtime() : od), widoczne ? 4000 : 500); }); }).start(); }
  private void zaladuj() { web.loadUrl(STRONA + "?t=" + System.currentTimeMillis() + "#konta"); }
  private static boolean odpowiada(int port) { for (int i = 0; i < 2; i++) try { HttpURLConnection c = (HttpURLConnection) new URL("http://127.0.0.1:" + port + "/renger/info").openConnection(); c.setConnectTimeout(3000); c.setReadTimeout(8000); boolean o = c.getResponseCode() == 200; c.disconnect(); if (o) return true; } catch (IOException ignored) {} return false; }
  @Override public void onBackPressed() { moveTaskToBack(true); }
  @Override protected void onDestroy() { h.removeCallbacksAndMessages(null); web.destroy(); super.onDestroy(); }

  private void odp(int id, Object ok, String blad) { h.post(() -> web.evaluateJavascript("window.__renger&&window.__renger(" + id + "," + (ok == null ? "null" : ok instanceof String ? JSONObject.quote((String) ok) : ok.toString()) + "," + (blad == null ? "null" : JSONObject.quote(blad)) + ")", null)); }
  private static String nazwa(String n) { return n.replaceAll("[^\\p{L}\\p{N} ._-]", "_"); }
  private void zapisz(int id, String n, String typ) { czekaId = id; startActivityForResult(new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(typ).putExtra(Intent.EXTRA_TITLE, nazwa(n)), 2); }

  /** Wąski most dla ekranów z tej aplikacji (innych stron okno nie otwiera). */
  private class Most {
    @JavascriptInterface public String dane() { try { JSONObject s = serwer; return new JSONObject().put("program", "serwer").put("telefon", true).put("bezUsypiania", bezUsypiania()).put("wersja", getPackageManager().getPackageInfo(getPackageName(), 0).versionName)
          .put("polaczenie", new JSONObject().put("rodzaj", "lokalny").put("url", "http://127.0.0.1:" + s.getInt("port")).put("klucz", s.getString("klucz")).put("nazwa", s.getString("nazwa"))).toString(); } catch (Exception e) { return "null"; } }
    @JavascriptInterface public void wywolaj(int id, String n, String arg) { h.post(() -> { try { JSONArray a = new JSONArray(arg); switch (n) {
        case "kluczStartowy": { String t = Pliki.czytaj(Pliki.dziala(MainActivity.this)); odp(id, t == null ? null : new JSONObject(t).isNull("start") ? null : new JSONObject(t).getString("start"), null); break; }
        case "zapiszTekst": plikDoZapisu = null; doZapisu = a.getString(1).getBytes(StandardCharsets.UTF_8); zapisz(id, a.getString(0), "text/plain"); break;
        case "zapiszKopie": { File f = new File(new File(Pliki.dane(MainActivity.this), "kopie"), new File(a.getString(0)).getName()); if (!f.isFile()) throw new IOException("Nie ma tej kopii"); doZapisu = null; plikDoZapisu = f; zapisz(id, f.getName(), "application/gzip"); break; }
        case "plikKopii": czekaId = id; startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), 3); break;
        case "bateria": prosOBaterie(); odp(id, true, null); break;
        case "ponow": odp(id, true, null); zaladuj(); break;
        default: odp(id, null, "Niedostępne w telefonie"); } } catch (Exception e) { odp(id, null, e.getMessage()); } }); }
  }
  @Override protected void onActivityResult(int k, int w, Intent i) { final int id = czekaId; if (k != 2 && k != 3) return; if (w != RESULT_OK || i == null || i.getData() == null) { odp(id, k == 2 ? false : null, null); return; } final Uri u = i.getData();
    new Thread(() -> { try {
        if (k == 2) { try (OutputStream o = getContentResolver().openOutputStream(u, "wt"); InputStream z = plikDoZapisu != null ? new FileInputStream(plikDoZapisu) : new ByteArrayInputStream(doZapisu)) { kopiuj(z, o); } odp(id, true, null); return; }
        String n = "kopia.tar.gz"; try (android.database.Cursor c = getContentResolver().query(u, new String[] { OpenableColumns.DISPLAY_NAME }, null, null, null)) { if (c != null && c.moveToFirst() && c.getString(0) != null) n = nazwa(c.getString(0)); }
        File d = new File(getCacheDir(), "przywracanie"); Pliki.usun(d); d.mkdirs(); File f = new File(d, n); try (InputStream z = getContentResolver().openInputStream(u); OutputStream o = new FileOutputStream(f)) { kopiuj(z, o); } odp(id, f.getPath(), null);
      } catch (Exception e) { odp(id, null, "Nie udało się: " + e.getMessage()); } }).start(); }
  private static void kopiuj(InputStream z, OutputStream o) throws IOException { byte[] b = new byte[65536]; int n; while ((n = z.read(b)) > 0) o.write(b, 0, n); }
}
