package dev.benz.devlab;

import android.app.Activity;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import java.util.ArrayDeque;

abstract class LabActivity extends Activity {
    LinearLayout body;
    final Handler main = new Handler(Looper.getMainLooper());

    abstract void build();

    String label() {
        return getClass().getSimpleName().replace("Activity", "");
    }

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        ScrollView scroll = new ScrollView(this);
        body = new LinearLayout(this);
        body.setOrientation(LinearLayout.VERTICAL);
        int pad = Ui.dp(this, 16);
        body.setPadding(pad, pad, pad, pad);
        scroll.addView(body);
        setContentView(scroll);
        setTitle(label());
        add(Ui.text(this, label(), 22, true));
        build();
    }

    <T extends View> T add(T view) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.topMargin = Ui.dp(this, 6);
        body.addView(view, lp);
        return view;
    }

    void section(String title) {
        TextView t = Ui.text(this, title, 15, true);
        t.setPadding(0, Ui.dp(this, 18), 0, 0);
        t.setTextColor(0xFF0A62D6);
        add(t);
    }

    TextView note(String s) {
        TextView t = Ui.text(this, s, 12, false);
        t.setAlpha(0.7f);
        return add(t);
    }

    Button action(String label, Runnable run) {
        return add(Ui.button(this, label, v -> run.run()));
    }

    Button toggle(String label, Toggle on) {
        final boolean[] state = {false};
        final Button b = Ui.button(this, label + ": off", null);
        b.setOnClickListener(v -> {
            state[0] = !state[0];
            b.setText(label + ": " + (state[0] ? "on" : "off"));
            on.set(state[0]);
        });
        return add(b);
    }

    Out output() {
        return new Out(add(Ui.mono(this)), main);
    }

    interface Toggle {
        void set(boolean on);
    }

    static final class Out {
        private final TextView view;
        private final Handler handler;
        private final ArrayDeque<String> lines = new ArrayDeque<>();

        Out(TextView view, Handler handler) {
            this.view = view;
            this.handler = handler;
        }

        void add(String line) {
            handler.post(() -> {
                lines.addLast(line);
                while (lines.size() > 40) lines.removeFirst();
                view.setText(String.join("\n", lines));
            });
        }

        void set(String text) {
            handler.post(() -> view.setText(text));
        }
    }
}
