package pl.sknexilis.rengerserwer;

import android.content.Context;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.Base64;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.*;
import java.util.zip.*;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;

/** Ścieżki serwera, rozpakowanie silnika i klucz do sekretów (chroniony przez Android Keystore). */
final class Pliki {
  private Pliki() {}
  static File dane(Context c) { return new File(c.getFilesDir(), "RENGER-dane"); }
  static File silnik(Context c) { return new File(c.getFilesDir(), "silnik"); }
  static File dziala(Context c) { return new File(c.getFilesDir(), "serwer-dziala.json"); }
  static File stop(Context c) { return new File(c.getFilesDir(), "stop"); }
  static File wylaczony(Context c) { return new File(c.getFilesDir(), "wylaczony"); }
  static File adresy(Context c) { return new File(c.getFilesDir(), "adresy.json"); }
  static File dziennik(Context c) { return new File(c.getFilesDir(), "serwer.log"); }

  static String czytaj(File f) { try { return new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8); } catch (IOException e) { return null; } }
  static void pisz(File f, String t) throws IOException {
    File x = new File(f.getPath() + ".tmp"); Files.write(x.toPath(), t.getBytes(StandardCharsets.UTF_8)); Files.move(x.toPath(), f.toPath(), StandardCopyOption.REPLACE_EXISTING);
  }
  static void usun(File f) { File[] l = f.listFiles(); if (l != null) for (File x : l) usun(x); f.delete(); }

  /** Po instalacji lub aktualizacji rozpakowuje silnik serwera z aplikacji. Danych nie rusza. */
  static void rozpakujSilnik(Context c) throws Exception {
    String wersja = String.valueOf(c.getPackageManager().getPackageInfo(c.getPackageName(), 0).lastUpdateTime);
    File cel = silnik(c), znak = new File(cel, "wersja.txt"); if (wersja.equals(czytaj(znak))) return;
    File tmp = new File(cel.getPath() + ".nowy"); usun(tmp); tmp.mkdirs(); String baza = tmp.getCanonicalPath() + File.separator;
    try (ZipInputStream z = new ZipInputStream(new BufferedInputStream(c.getAssets().open("silnik.zip")))) {
      byte[] b = new byte[65536]; ZipEntry e;
      while ((e = z.getNextEntry()) != null) {
        File f = new File(tmp, e.getName()); if (!f.getCanonicalPath().startsWith(baza) && !e.isDirectory()) throw new IOException("Zła ścieżka");
        if (e.isDirectory()) { f.mkdirs(); continue; } f.getParentFile().mkdirs();
        try (OutputStream o = new FileOutputStream(f)) { int n; while ((n = z.read(b)) > 0) o.write(b, 0, n); }
      }
    }
    pisz(new File(tmp, "wersja.txt"), wersja); usun(cel); if (!tmp.renameTo(cel)) throw new IOException("Nie rozpakowano silnika");
  }

  /** 32 losowe bajty zaszyfrowane kluczem z Android Keystore. Nimi serwer szyfruje swoje sekrety. */
  static String klucz(Context c) throws Exception {
    KeyStore ks = KeyStore.getInstance("AndroidKeyStore"); ks.load(null); String nazwa = "renger-serwer"; File f = new File(c.getFilesDir(), "klucz.dat");
    if (!ks.containsAlias(nazwa)) {
      KeyGenerator g = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
      g.init(new KeyGenParameterSpec.Builder(nazwa, KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).setKeySize(256).build()); g.generateKey();
    }
    SecretKey k = (SecretKey) ks.getKey(nazwa, null); Cipher a = Cipher.getInstance("AES/GCM/NoPadding"); String t = czytaj(f); byte[] tajne;
    if (t != null) { String[] p = t.split("\\."); a.init(Cipher.DECRYPT_MODE, k, new GCMParameterSpec(128, Base64.decode(p[0], Base64.NO_WRAP))); tajne = a.doFinal(Base64.decode(p[1], Base64.NO_WRAP)); }
    else { tajne = new byte[32]; new SecureRandom().nextBytes(tajne); a.init(Cipher.ENCRYPT_MODE, k); pisz(f, Base64.encodeToString(a.getIV(), Base64.NO_WRAP) + "." + Base64.encodeToString(a.doFinal(tajne), Base64.NO_WRAP)); }
    StringBuilder s = new StringBuilder(); for (byte x : tajne) s.append(String.format("%02x", x)); return s.toString();
  }
}
