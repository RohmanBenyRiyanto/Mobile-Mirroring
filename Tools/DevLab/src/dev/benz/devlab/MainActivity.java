package dev.benz.devlab;

import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.os.Build;
import android.os.Process;
import android.widget.TextView;

public final class MainActivity extends LabActivity {
    private TextView counters;

    @Override String label() {
        return "Benz Dev Lab";
    }

    @Override void build() {
        boolean debuggable = (getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0;
        TextView info = Ui.mono(this);
        info.setText("package     " + getPackageName()
                + "\ndebuggable  " + Ui.bool(debuggable)
                + "\npid         " + Process.myPid()
                + "\nandroid     " + Build.VERSION.RELEASE + " (API " + Build.VERSION.SDK_INT + ")"
                + "\ndevice      " + Build.MANUFACTURER + " " + Build.MODEL
                + "\ndensity     " + getResources().getDisplayMetrics().densityDpi + " dpi");
        add(info);
        counters = add(Ui.mono(this));
        note(debuggable
                ? "Debug flavor: Database Inspector and App Inspection can open this app."
                : "Locked flavor: not debuggable, so Benz Mirror should refuse to inspect it and say why.");

        section("Labs");
        lab("Logs and crashes", LogLabActivity.class);
        lab("Network and API hits", NetworkLabActivity.class);
        lab("Local data (SQLite, prefs, files)", DataLabActivity.class);
        lab("UI inspector and design", UiLabActivity.class);
        lab("Performance", PerfLabActivity.class);
        lab("Touch, scroll and keyboard", TouchLabActivity.class);
        lab("Location, network and settings", EnvLabActivity.class);
        lab("WebView: a web page inside the app", WebViewLabActivity.class);
        lab("Canvas: UI drawn by the app itself", CanvasLabActivity.class);
        lab("Probe: disposable screen", ProbeActivity.class);
    }

    private void lab(String title, Class<?> target) {
        action(title, () -> startActivity(new Intent(this, target)));
    }

    @Override protected void onResume() {
        super.onResume();
        counters.setText("activities created   " + DevLab.created.get() + "\nactivities destroyed " + DevLab.destroyed.get());
    }
}
