package dev.benz.devlab;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.os.Build;
import android.os.SystemClock;
import android.text.InputType;
import android.util.SparseArray;
import android.view.GestureDetector;
import android.view.MotionEvent;
import android.view.ScaleGestureDetector;
import android.view.View;
import android.view.WindowInsets;
import android.widget.Button;
import android.widget.EditText;
import android.widget.GridLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

public final class TouchLabActivity extends LabActivity {
    private TextView keyboard;
    private Out log;
    private final int[] taps = new int[12];
    private final Button[] cells = new Button[12];

    @Override String label() {
        return "Touch, scroll and keyboard";
    }

    @Override void build() {
        keyboard = Ui.mono(this);
        add(keyboard);
        keyboard.setText("keyboard: hidden");
        getWindow().getDecorView().setOnApplyWindowInsetsListener((v, insets) -> {
            if (Build.VERSION.SDK_INT >= 30) keyboard.setText("keyboard: " + (insets.isVisible(WindowInsets.Type.ime()) ? "SHOWN" : "hidden"));
            return v.onApplyWindowInsets(insets);
        });

        section("Touch pad");
        note("Touch with several fingers, drag, double-tap, long-press or pinch. The last event is listed below.");
        log = output();
        TouchPad pad = new TouchPad(this, line -> log.set(line));
        add(pad).getLayoutParams().height = Ui.dp(this, 220);

        section("Joystick");
        note("Drag inside the circle. Useful for a keymap joystick or aim element.");
        TextView reading = Ui.mono(this);
        reading.setText("dx 0.00   dy 0.00");
        add(reading);
        add(new JoystickView(this, (dx, dy) -> reading.setText(String.format("dx %.2f   dy %.2f", dx, dy)))).getLayoutParams().height = Ui.dp(this, 200);

        section("Tap targets");
        note("Twelve buttons. A keymap key mapped to a button should raise its counter. Long-press adds 10.");
        GridLayout grid = new GridLayout(this);
        grid.setColumnCount(4);
        for (int i = 0; i < cells.length; i++) {
            final int n = i;
            Button b = Ui.button(this, "B" + (i + 1) + "\n0", null);
            b.setOnClickListener(v -> bump(n, 1));
            b.setOnLongClickListener(v -> {
                bump(n, 10);
                return true;
            });
            cells[i] = b;
            GridLayout.LayoutParams lp = new GridLayout.LayoutParams(GridLayout.spec(GridLayout.UNDEFINED, 1f), GridLayout.spec(GridLayout.UNDEFINED, 1f));
            lp.width = 0;
            grid.addView(b, lp);
        }
        add(grid);

        section("Scroll area");
        note("Two-finger scroll or the mouse wheel on the Mac should move this list. The offset is shown above it.");
        TextView offset = Ui.mono(this);
        offset.setText("scrollY 0");
        add(offset);
        ScrollView inner = new ScrollView(this);
        LinearLayout rows = new LinearLayout(this);
        rows.setOrientation(LinearLayout.VERTICAL);
        for (int i = 1; i <= 120; i++) {
            TextView t = Ui.text(this, "Row " + i, 16, false);
            t.setPadding(Ui.dp(this, 12), Ui.dp(this, 10), Ui.dp(this, 12), Ui.dp(this, 10));
            t.setBackgroundColor(i % 2 == 0 ? 0x0F000000 : 0x00000000);
            rows.addView(t);
        }
        inner.addView(rows);
        inner.setOnScrollChangeListener((v, x, y, ox, oy) -> offset.setText("scrollY " + y + "   delta " + (y - oy)));
        inner.setOnTouchListener((v, e) -> {
            v.getParent().requestDisallowInterceptTouchEvent(true);
            return false;
        });
        add(inner).getLayoutParams().height = Ui.dp(this, 240);

        section("Text fields (opens the phone keyboard)");
        note("With \"Pause the keymap while the phone's keyboard is open\" on, the keymap should switch off here.");
        field("Single line", InputType.TYPE_CLASS_TEXT, 1);
        field("Several lines", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE, 4);
        field("Number", InputType.TYPE_CLASS_NUMBER, 1);
        field("Password", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD, 1);
        field("Search", InputType.TYPE_CLASS_TEXT, 1);
    }

    private void field(String hint, int type, int lines) {
        EditText e = new EditText(this);
        e.setHint(hint);
        e.setInputType(type);
        e.setMinLines(lines);
        add(e);
    }

    private void bump(int n, int by) {
        taps[n] += by;
        cells[n].setText("B" + (n + 1) + "\n" + taps[n]);
    }

    interface Lines {
        void line(String text);
    }

    interface Stick {
        void moved(float dx, float dy);
    }

    private static final class TouchPad extends View {
        private final SparseArray<float[]> pointers = new SparseArray<>();
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Lines lines;
        private final GestureDetector gestures;
        private final ScaleGestureDetector scale;
        private String last = "waiting for touch";
        private String gesture = "";
        private float zoom = 1f;
        private int events;
        private long windowStart = SystemClock.uptimeMillis();
        private int rate;

        TouchPad(Context c, Lines lines) {
            super(c);
            this.lines = lines;
            setBackgroundColor(0xFF1B2733);
            paint.setTextSize(Ui.dp(c, 12));
            gestures = new GestureDetector(c, new GestureDetector.SimpleOnGestureListener() {
                @Override public boolean onDown(MotionEvent e) {
                    return true;
                }
                @Override public boolean onSingleTapConfirmed(MotionEvent e) {
                    gesture = "tap";
                    return true;
                }
                @Override public boolean onDoubleTap(MotionEvent e) {
                    gesture = "double tap";
                    return true;
                }
                @Override public void onLongPress(MotionEvent e) {
                    gesture = "long press";
                    report();
                }
                @Override public boolean onScroll(MotionEvent a, MotionEvent b, float dx, float dy) {
                    gesture = String.format("scroll dx %.0f dy %.0f", dx, dy);
                    return true;
                }
                @Override public boolean onFling(MotionEvent a, MotionEvent b, float vx, float vy) {
                    gesture = String.format("fling vx %.0f vy %.0f", vx, vy);
                    return true;
                }
            });
            scale = new ScaleGestureDetector(c, new ScaleGestureDetector.SimpleOnScaleGestureListener() {
                @Override public boolean onScale(ScaleGestureDetector d) {
                    zoom = Math.max(0.2f, Math.min(5f, zoom * d.getScaleFactor()));
                    gesture = String.format("pinch zoom %.2fx", zoom);
                    return true;
                }
            });
        }

        @Override public boolean onTouchEvent(MotionEvent e) {
            getParent().requestDisallowInterceptTouchEvent(true);
            gestures.onTouchEvent(e);
            scale.onTouchEvent(e);
            int action = e.getActionMasked();
            if (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_POINTER_DOWN || action == MotionEvent.ACTION_MOVE) {
                for (int i = 0; i < e.getPointerCount(); i++) pointers.put(e.getPointerId(i), new float[]{e.getX(i), e.getY(i)});
            }
            if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) pointers.clear();
            if (action == MotionEvent.ACTION_POINTER_UP) pointers.remove(e.getPointerId(e.getActionIndex()));
            events++;
            long now = SystemClock.uptimeMillis();
            if (now - windowStart >= 1000) {
                rate = events;
                events = 0;
                windowStart = now;
            }
            last = MotionEvent.actionToString(action) + "  fingers " + e.getPointerCount()
                    + String.format("  x %.0f y %.0f  pressure %.2f", e.getX(), e.getY(), e.getPressure());
            report();
            invalidate();
            return true;
        }

        private void report() {
            lines.line(last + "\n" + gesture + "\nevents per second " + rate);
        }

        @Override protected void onDraw(Canvas canvas) {
            paint.setColor(0x22FFFFFF);
            for (int i = 1; i < 4; i++) {
                canvas.drawLine(getWidth() * i / 4f, 0, getWidth() * i / 4f, getHeight(), paint);
                canvas.drawLine(0, getHeight() * i / 4f, getWidth(), getHeight() * i / 4f, paint);
            }
            for (int i = 0; i < pointers.size(); i++) {
                float[] p = pointers.valueAt(i);
                paint.setColor(0xFFFFC107);
                canvas.drawCircle(p[0], p[1], Ui.dp(getContext(), 28) * zoom, paint);
                paint.setColor(0xFFFFFFFF);
                canvas.drawText("id " + pointers.keyAt(i), p[0] + 12, p[1] - 12, paint);
            }
        }
    }

    private static final class JoystickView extends View {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Stick stick;
        private float dx, dy;

        JoystickView(Context c, Stick stick) {
            super(c);
            this.stick = stick;
            setBackgroundColor(0xFF1B2733);
        }

        @Override public boolean onTouchEvent(MotionEvent e) {
            getParent().requestDisallowInterceptTouchEvent(true);
            float cx = getWidth() / 2f, cy = getHeight() / 2f, r = Math.min(cx, cy) * 0.8f;
            if (e.getActionMasked() == MotionEvent.ACTION_UP || e.getActionMasked() == MotionEvent.ACTION_CANCEL) {
                dx = 0;
                dy = 0;
            } else {
                float x = (e.getX() - cx) / r, y = (e.getY() - cy) / r;
                float len = (float) Math.hypot(x, y);
                if (len > 1) {
                    x /= len;
                    y /= len;
                }
                dx = x;
                dy = y;
            }
            stick.moved(dx, dy);
            invalidate();
            return true;
        }

        @Override protected void onDraw(Canvas canvas) {
            float cx = getWidth() / 2f, cy = getHeight() / 2f, r = Math.min(cx, cy) * 0.8f;
            paint.setStyle(Paint.Style.STROKE);
            paint.setStrokeWidth(4);
            paint.setColor(0x66FFFFFF);
            canvas.drawCircle(cx, cy, r, paint);
            paint.setStyle(Paint.Style.FILL);
            paint.setColor(0xFF0A62D6);
            canvas.drawCircle(cx + dx * r, cy + dy * r, r / 3f, paint);
        }
    }
}
