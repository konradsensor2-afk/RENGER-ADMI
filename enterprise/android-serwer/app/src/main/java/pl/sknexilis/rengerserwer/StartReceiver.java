package pl.sknexilis.rengerserwer;

import android.content.*;

/** Po włączeniu telefonu albo aktualizacji serwer rusza sam, chyba że ktoś go zatrzymał. */
public class StartReceiver extends BroadcastReceiver {
  @Override public void onReceive(Context c, Intent i) {
    String a = i.getAction(); if (!Intent.ACTION_BOOT_COMPLETED.equals(a) && !Intent.ACTION_MY_PACKAGE_REPLACED.equals(a)) return;
    if (Pliki.dane(c).exists() && !Pliki.wylaczony(c).exists()) SerwerService.uruchom(c);
  }
}
