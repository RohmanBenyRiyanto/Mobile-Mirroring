package dev.benz.devlab;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.os.SystemClock;
import android.view.Choreographer;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;

public final class PerfLabActivity extends LabActivity {
    private final AtomicInteger choreographerFrames = new AtomicInteger();
    private final AtomicInteger surfaceFrames = new AtomicInteger();
    private final AtomicInteger hwuiFrames = new AtomicInteger();
    private final List<byte[]> memory = new ArrayList<>();
    private final List<Thread> burners = new ArrayList<>();
    private volatile boolean burning;
    private volatile boolean churning;
    private volatile boolean jank;
    private volatile int jankMs = 120;
    private volatile int surfaceFps = 60;
    private volatile boolean surfaceOn;
    private boolean hwuiOn;
    private boolean ticking = true;
    private TextView meter;
    private HwuiView hwui;
    private SurfaceView surface;
    private final Choreographer.FrameCallback vsync = new Choreographer.FrameCallback() {
        @Override public void doFrame(long nanos) {
            choreographerFrames.incrementAndGet();
            if (ticking) Choreographer.getInstance().postFrameCallback(this);
        }
    };

    @Override String label() {
        return "Performance";
    }

    @Override void build() {
        meter = Ui.mono(this);
        add(meter);
        note("These counters come from inside the app. Compare them with the numbers in the Benz Mirror game panel\nand Performance sidebar: they should agree within a frame or two.");
        Choreographer.getInstance().postFrameCallback(vsync);
        tick();

        section("Frame sources");
        note("Normal drawing goes through the UI renderer. A SurfaceView draws on its own thread, like a game does,\nand only shows up in the frame rate when the phone is asked about surface layers.");
        toggle("UI animation (UI renderer)", on -> {
            hwuiOn = on;
            hwui.setVisibility(on ? View.VISIBLE : View.GONE);
            hwui.running = on;
            if (on) hwui.postInvalidateOnAnimation();
        });
        hwui = new HwuiView(this);
        hwui.setVisibility(View.GONE);
        add(hwui).getLayoutParams().height = Ui.dp(this, 120);

        action("Surface target: 60 fps  (tap to cycle 30 / 60 / 90 / 120)", () -> {
            surfaceFps = surfaceFps == 30 ? 60 : surfaceFps == 60 ? 90 : surfaceFps == 90 ? 120 : 30;
            note("Surface target is now " + surfaceFps + " fps");
        });
        toggle("SurfaceView animation (game-like)", on -> {
            surfaceOn = on;
            surface.setVisibility(on ? View.VISIBLE : View.GONE);
            if (on) startSurface();
        });
        surface = new SurfaceView(this);
        surface.setVisibility(View.GONE);
        add(surface).getLayoutParams().height = Ui.dp(this, 160);

        section("Make it hurt");
        toggle("Jank: block the UI thread every 500 ms", on -> {
            jank = on;
            if (on) main.post(jankTask);
        });
        action("Jank length: 120 ms  (tap to cycle 60 / 120 / 300 / 800)", () -> {
            jankMs = jankMs == 60 ? 120 : jankMs == 120 ? 300 : jankMs == 300 ? 800 : 60;
            note("Jank length is now " + jankMs + " ms");
        });
        toggle("CPU burn: 4 threads", on -> {
            burning = on;
            if (!on) return;
            for (int i = 0; i < 4; i++) {
                Thread t = new Thread(() -> {
                    double x = 1;
                    while (burning) x = Math.sin(x) * Math.cos(x) + Math.sqrt(x + 1);
                }, "devlab-burn-" + i);
                burners.add(t);
                t.start();
            }
        });
        toggle("Garbage churn", on -> {
            churning = on;
            if (!on) return;
            new Thread(() -> {
                while (churning) {
                    byte[][] junk = new byte[64][];
                    for (int i = 0; i < junk.length; i++) junk[i] = new byte[16 * 1024];
                    SystemClock.sleep(2);
                }
            }, "devlab-churn").start();
        });
        action("Hold 50 MB more memory", () -> {
            byte[] chunk = new byte[50 * 1024 * 1024];
            java.util.Arrays.fill(chunk, (byte) 1);
            synchronized (memory) {
                memory.add(chunk);
            }
        });
        action("Release the held memory", () -> {
            synchronized (memory) {
                memory.clear();
            }
            System.gc();
        });
    }

    private final Runnable jankTask = new Runnable() {
        @Override public void run() {
            if (!jank) return;
            SystemClock.sleep(jankMs);
            main.postDelayed(this, 500);
        }
    };

    private void startSurface() {
        SurfaceHolder holder = surface.getHolder();
        Thread t = new Thread(() -> {
            Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
            long frame = 0;
            long next = System.nanoTime();
            while (surfaceOn) {
                if (!holder.getSurface().isValid()) {
                    SystemClock.sleep(20);
                    continue;
                }
                Canvas c = holder.lockCanvas();
                if (c != null) {
                    c.drawColor(0xFF101820);
                    int w = c.getWidth(), h = c.getHeight();
                    for (int i = 0; i < 24; i++) {
                        paint.setColor(Color.HSVToColor(new float[]{(i * 15 + frame * 3) % 360, 0.8f, 1f}));
                        float x = (float) ((Math.sin((frame + i * 9) / 30.0) * 0.5 + 0.5) * w);
                        float y = (float) ((Math.cos((frame + i * 5) / 41.0) * 0.5 + 0.5) * h);
                        c.drawCircle(x, y, h / 10f, paint);
                    }
                    paint.setColor(Color.WHITE);
                    paint.setTextSize(h / 8f);
                    c.drawText("frame " + frame, 12, h - 12, paint);
                    holder.unlockCanvasAndPost(c);
                    surfaceFrames.incrementAndGet();
                    frame++;
                }
                next += 1_000_000_000L / surfaceFps;
                long wait = (next - System.nanoTime()) / 1_000_000;
                if (wait > 0) SystemClock.sleep(wait);
                else next = System.nanoTime();
            }
        }, "devlab-surface");
        t.start();
    }

    private void tick() {
        main.postDelayed(() -> {
            if (!ticking) return;
            meter.setText("UI frames (Choreographer)   " + choreographerFrames.getAndSet(0) + " / s"
                    + "\nUI animation draws          " + hwuiFrames.getAndSet(0) + " / s" + (hwuiOn ? "" : "  (off)")
                    + "\nSurfaceView frames          " + surfaceFrames.getAndSet(0) + " / s" + (surfaceOn ? "  (target " + surfaceFps + ")" : "  (off)")
                    + "\njank " + (jank ? jankMs + " ms every 500 ms" : "off") + "   cpu burn " + (burning ? "on" : "off")
                    + "   held memory " + heldMb() + " MB");
            tick();
        }, 1000);
    }

    private int heldMb() {
        synchronized (memory) {
            return memory.size() * 50;
        }
    }

    @Override protected void onDestroy() {
        ticking = false;
        surfaceOn = false;
        burning = false;
        churning = false;
        jank = false;
        super.onDestroy();
    }

    private final class HwuiView extends View {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        volatile boolean running;
        private long frame;

        HwuiView(Context c) {
            super(c);
            setBackgroundColor(0xFF182030);
        }

        @Override protected void onDraw(Canvas canvas) {
            int w = getWidth(), h = getHeight();
            for (int i = 0; i < 16; i++) {
                paint.setColor(Color.HSVToColor(new float[]{(i * 22 + frame * 4) % 360, 0.7f, 1f}));
                float x = (float) ((Math.sin((frame + i * 11) / 28.0) * 0.5 + 0.5) * w);
                float y = (float) ((Math.cos((frame + i * 7) / 37.0) * 0.5 + 0.5) * h);
                canvas.drawCircle(x, y, h / 8f, paint);
            }
            frame++;
            hwuiFrames.incrementAndGet();
            if (running) postInvalidateOnAnimation();
        }
    }
}
