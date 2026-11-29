package dev.benz.devlab;

import android.app.Activity;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;
import android.os.Bundle;
import android.os.SystemClock;
import android.util.Log;
import android.view.MotionEvent;
import android.view.SurfaceHolder;
import android.view.SurfaceView;

public final class CanvasLabActivity extends Activity {
    private SurfaceView surface;
    private volatile boolean running;
    private volatile String last = "touch a button";
    private volatile int taps;
    private final RectF[] buttons = new RectF[3];

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        setTitle("Canvas");
        surface = new SurfaceView(this) {
            @Override public boolean onTouchEvent(MotionEvent e) {
                if (e.getActionMasked() == MotionEvent.ACTION_DOWN) {
                    for (int i = 0; i < buttons.length; i++) {
                        if (buttons[i] != null && buttons[i].contains(e.getX(), e.getY())) {
                            taps++;
                            last = "button " + (i + 1) + " tapped, total " + taps;
                            Log.i("DevLab/Canvas", last);
                        }
                    }
                }
                return true;
            }
        };
        setContentView(surface);
        surface.getHolder().addCallback(new SurfaceHolder.Callback() {
            @Override public void surfaceCreated(SurfaceHolder h) {
                running = true;
                new Thread(() -> loop(h), "devlab-canvas").start();
            }
            @Override public void surfaceChanged(SurfaceHolder h, int f, int w, int hh) {}
            @Override public void surfaceDestroyed(SurfaceHolder h) {
                running = false;
            }
        });
    }

    private void loop(SurfaceHolder holder) {
        Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
        Paint text = new Paint(Paint.ANTI_ALIAS_FLAG);
        long frame = 0;
        while (running) {
            Canvas c = holder.lockCanvas();
            if (c == null) {
                SystemClock.sleep(10);
                continue;
            }
            int w = c.getWidth(), h = c.getHeight();
            float d = getResources().getDisplayMetrics().density;
            c.drawColor(0xFFF2F2F2);
            text.setColor(0xFF111111);
            text.setTextSize(24 * d);
            c.drawText("Canvas lab", 24 * d, 90 * d, text);
            text.setTextSize(14 * d);
            c.drawText("Drawn by the app itself, with no Android views.", 24 * d, 120 * d, text);
            c.drawText("An accessibility-based inspector sees almost nothing here.", 24 * d, 142 * d, text);
            for (int i = 0; i < buttons.length; i++) {
                float top = (180 + i * 72) * d;
                buttons[i] = new RectF(24 * d, top, w - 24 * d, top + 56 * d);
                fill.setColor(i == 1 ? 0xFF0A62D6 : 0xFF444444);
                c.drawRoundRect(buttons[i], 12 * d, 12 * d, fill);
                text.setColor(Color.WHITE);
                text.setTextSize(16 * d);
                c.drawText("Button " + (i + 1), buttons[i].left + 20 * d, buttons[i].centerY() + 6 * d, text);
            }
            text.setColor(0xFF111111);
            text.setTextSize(13 * d);
            c.drawText(last, 24 * d, (180 + 3 * 72 + 20) * d, text);
            float x = (float) ((Math.sin(frame / 20.0) * 0.5 + 0.5) * (w - 80 * d));
            fill.setColor(0xFFD32F2F);
            c.drawCircle(40 * d + x, h - 80 * d, 24 * d, fill);
            holder.unlockCanvasAndPost(c);
            frame++;
            SystemClock.sleep(16);
        }
    }
}
