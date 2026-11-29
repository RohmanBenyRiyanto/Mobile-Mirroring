package dev.benz.devlab;

import android.os.Process;
import android.os.SystemClock;
import android.util.Log;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

public final class LogLabActivity extends LabActivity {
    private static final String TAG = "DevLab/Logs";
    private volatile boolean bursting;

    @Override String label() {
        return "Logs and crashes";
    }

    @Override void build() {
        Out out = output();
        out.set("Open Logcat in Benz Mirror (Developer mode), then press the buttons.\nCrash buttons end the app on purpose.");

        section("Levels and formats");
        action("One line at every level", () -> {
            Log.v(TAG, "verbose message");
            Log.d(TAG, "debug message");
            Log.i(TAG, "info message");
            Log.w(TAG, "warning message");
            Log.e(TAG, "error message");
            Log.wtf(TAG, "what a terrible failure (does not crash)");
            out.add("logged V D I W E WTF");
        });
        action("Several tags", () -> {
            for (String tag : new String[]{"Auth", "Cart", "Sync", "Payments", "Render"}) Log.i("DevLab/" + tag, "message from " + tag);
            out.add("logged 5 tags");
        });
        action("Multi-line message", () -> {
            Log.i(TAG, "line one\nline two\n    indented line three\nline four");
            out.add("logged a 4-line message");
        });
        action("Very long line (6000 chars)", () -> {
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < 600; i++) sb.append("0123456789");
            Log.i(TAG, sb.toString());
            out.add("logged 6000 chars");
        });
        action("Unicode and emoji", () -> {
            Log.i(TAG, "Halo dunia | 你好，世界 | こんにちは | مرحبا | Привет | 😀🎮🔥");
            out.add("logged unicode");
        });
        action("JSON payload", () -> {
            Log.d(TAG, "{\"user\":{\"id\":42,\"name\":\"Beny\",\"roles\":[\"admin\",\"dev\"]},\"ok\":true,\"score\":12.5}");
            out.add("logged json");
        });
        action("Handled exception with cause chain", () -> {
            try {
                throw new RuntimeException("outer failure", new IllegalStateException("middle failure", new IOException("root cause: disk full")));
            } catch (RuntimeException e) {
                Log.e(TAG, "caught a handled exception", e);
                out.add("logged exception chain");
            }
        });
        toggle("Burst: 200 lines per second", on -> {
            bursting = on;
            if (!on) return;
            new Thread(() -> {
                int n = 0;
                while (bursting) {
                    Log.d(TAG + "/Burst", "burst line " + (++n));
                    SystemClock.sleep(5);
                }
                out.add("burst stopped after " + n + " lines");
            }, "devlab-burst").start();
        });

        section("Crashes (the app closes)");
        action("Uncaught exception on the main thread", () -> {
            throw new RuntimeException("DevLab test crash on the main thread");
        });
        action("Uncaught exception on a background thread", () -> new Thread(() -> {
            throw new IllegalStateException("DevLab test crash on a background thread");
        }, "devlab-crash-thread").start());
        action("NullPointerException", () -> {
            String s = null;
            Log.i(TAG, "length is " + s.length());
        });
        action("Crash with a deep stack (40 frames)", () -> deep(40));
        action("StackOverflowError", () -> recurse(0));
        action("OutOfMemoryError", () -> {
            List<long[]> hog = new ArrayList<>();
            while (true) hog.add(new long[Integer.MAX_VALUE / 8]);
        });
        action("Crash in 3 seconds (switch app first)", () -> main.postDelayed(() -> {
            throw new IllegalArgumentException("DevLab delayed crash");
        }, 3000));
        action("ANR: block the main thread for 12 s", () -> SystemClock.sleep(12000));
        action("Kill the process (SIGKILL)", () -> Process.killProcess(Process.myPid()));
        action("System.exit(1)", () -> System.exit(1));
    }

    private void deep(int depth) {
        if (depth == 0) throw new UnsupportedOperationException("DevLab crash from a deep stack");
        deep(depth - 1);
    }

    private int recurse(int n) {
        return recurse(n + 1) + 1;
    }
}
