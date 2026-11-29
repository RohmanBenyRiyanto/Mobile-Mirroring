package dev.benz.devlab;

import android.provider.Settings;
import android.util.Log;
import android.widget.TextView;

public final class ProbeActivity extends LabActivity {
    private TextView state;

    @Override String label() {
        return "Probe: disposable screen";
    }

    @Override void build() {
        state = Ui.mono(this);
        add(state);
        note("Turn on Don't keep activities in Benz Mirror, press Home, then come back. The counter below goes up\nbecause Android destroyed this screen and made a new one. Rotating the phone does the same.");
        action("Finish this screen", this::finish);
        Log.i("DevLab/Probe", "onCreate, instance=" + System.identityHashCode(this));
    }

    @Override protected void onResume() {
        super.onResume();
        int dontKeep = Settings.Global.getInt(getContentResolver(), Settings.Global.ALWAYS_FINISH_ACTIVITIES, 0);
        state.setText("instance            " + System.identityHashCode(this)
                + "\nactivities created   " + DevLab.created.get()
                + "\nactivities destroyed " + DevLab.destroyed.get()
                + "\nDon't keep activities: " + (dontKeep == 1 ? "on" : "off"));
    }
}
