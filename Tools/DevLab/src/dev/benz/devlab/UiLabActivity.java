package dev.benz.devlab;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.drawable.GradientDrawable;
import android.text.InputType;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.View;
import android.widget.ArrayAdapter;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.RadioButton;
import android.widget.RadioGroup;
import android.widget.SeekBar;
import android.widget.Spinner;
import android.widget.Switch;
import android.widget.TextView;

public final class UiLabActivity extends LabActivity {
    @Override String label() {
        return "UI inspector and design";
    }

    @Override void build() {
        DisplayMetrics m = getResources().getDisplayMetrics();
        TextView info = Ui.mono(this);
        info.setText("density     " + m.density + "  (" + m.densityDpi + " dpi)\nscreen      " + m.widthPixels + " x " + m.heightPixels + " px\n            "
                + Math.round(m.widthPixels / m.density) + " x " + Math.round(m.heightPixels / m.density) + " dp");
        add(info);

        section("Colors with known values");
        note("Use the colour picker on each swatch and compare with the hex written next to it.");
        String[] hex = {"#FF0000", "#00FF00", "#0000FF", "#0A62D6", "#123456", "#FFFFFF", "#000000", "#808080", "#FFC107"};
        for (String h : hex) swatch(h);

        section("Grid: sizes in dp");
        note("The boxes on the 4 dp / 8 dp grid line up; the red ones do not.");
        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.BOTTOM);
        int[] sizes = {8, 16, 24, 32, 7, 13, 15, 22};
        for (int s : sizes) {
            boolean onGrid = s % 4 == 0;
            View box = new View(this);
            box.setBackgroundColor(onGrid ? 0xFF0A62D6 : 0xFFD32F2F);
            box.setContentDescription("box " + s + " dp");
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(Ui.dp(this, s), Ui.dp(this, s));
            lp.rightMargin = Ui.dp(this, 8);
            row.addView(box, lp);
        }
        add(row);

        section("Widgets");
        TextView title = Ui.text(this, "Heading 24 sp bold", 24, true);
        title.setContentDescription("heading");
        add(title);
        add(Ui.text(this, "Body 16 sp regular text that wraps onto a second line when the screen is narrow enough to need it.", 16, false));
        TextView small = Ui.text(this, "Caption 11 sp", 11, false);
        small.setAlpha(0.6f);
        add(small);
        EditText hint = new EditText(this);
        hint.setHint("Email address");
        hint.setInputType(InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS);
        hint.setContentDescription("email field");
        add(hint);
        CheckBox check = new CheckBox(this);
        check.setText("Checked option");
        check.setChecked(true);
        add(check);
        Switch sw = new Switch(this);
        sw.setText("Switch option");
        add(sw);
        RadioGroup group = new RadioGroup(this);
        for (String o : new String[]{"One", "Two", "Three"}) {
            RadioButton rb = new RadioButton(this);
            rb.setText(o);
            group.addView(rb);
        }
        add(group);
        SeekBar seek = new SeekBar(this);
        seek.setProgress(40);
        add(seek);
        ProgressBar progress = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
        progress.setProgress(65);
        add(progress);
        Spinner spinner = new Spinner(this);
        spinner.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, new String[]{"Alpha", "Beta", "Gamma"}));
        add(spinner);
        action("Enabled button", () -> {});
        action("Disabled button", () -> {}).setEnabled(false);

        section("Edge cases for the inspector");
        note("Hidden, zero-size, transparent and overlapping views.");
        FrameLayout stack = new FrameLayout(this);
        stack.setContentDescription("overlap stack");
        for (int i = 0; i < 4; i++) {
            View layer = new View(this);
            layer.setBackgroundColor(Color.argb(160, 40 + i * 50, 100, 200 - i * 40));
            layer.setContentDescription("layer " + i);
            stack.addView(layer, new FrameLayout.LayoutParams(Ui.dp(this, 120 - i * 20), Ui.dp(this, 60), Gravity.START));
            ((FrameLayout.LayoutParams) layer.getLayoutParams()).leftMargin = Ui.dp(this, i * 24);
        }
        add(stack);
        View invisible = Ui.text(this, "Invisible text (takes space)", 14, false);
        invisible.setVisibility(View.INVISIBLE);
        add(invisible);
        View gone = Ui.text(this, "Gone text (takes no space)", 14, false);
        gone.setVisibility(View.GONE);
        add(gone);
        View zero = new View(this);
        zero.setContentDescription("zero size view");
        add(zero).getLayoutParams().height = 0;
        TextView half = Ui.text(this, "Text at 50% alpha", 16, false);
        half.setAlpha(0.5f);
        add(half);
        TextView rounded = Ui.text(this, "  Rounded, elevated card  ", 16, false);
        GradientDrawable shape = new GradientDrawable();
        shape.setColor(Color.WHITE);
        shape.setCornerRadius(Ui.dp(this, 16));
        shape.setStroke(Ui.dp(this, 1), 0xFF999999);
        rounded.setBackground(shape);
        rounded.setElevation(Ui.dp(this, 8));
        rounded.setPadding(Ui.dp(this, 16), Ui.dp(this, 16), Ui.dp(this, 16), Ui.dp(this, 16));
        add(rounded);
        LinearLayout nest = new LinearLayout(this);
        nest.setOrientation(LinearLayout.VERTICAL);
        LinearLayout cursor = nest;
        for (int i = 1; i <= 6; i++) {
            LinearLayout inner = new LinearLayout(this);
            inner.setOrientation(LinearLayout.VERTICAL);
            inner.setPadding(Ui.dp(this, 8), Ui.dp(this, 8), Ui.dp(this, 8), Ui.dp(this, 8));
            inner.setBackgroundColor(Color.argb(40, 10, 98, 214));
            inner.setContentDescription("nested level " + i);
            cursor.addView(inner);
            cursor = inner;
        }
        cursor.addView(Ui.text(this, "Six levels deep", 14, false));
        add(nest);

        section("Crosshair board");
        note("Marks sit at exact positions. Read them with the design overlay and compare with the printed values.");
        add(new MarkBoard(this)).getLayoutParams().height = Ui.dp(this, 240);
    }

    private void swatch(String hex) {
        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        View box = new View(this);
        box.setBackgroundColor(Color.parseColor(hex));
        box.setContentDescription("swatch " + hex);
        row.addView(box, new LinearLayout.LayoutParams(Ui.dp(this, 72), Ui.dp(this, 40)));
        TextView label = Ui.text(this, "  " + hex, 14, true);
        row.addView(label);
        add(row);
    }

    private static final class MarkBoard extends View {
        private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint text = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint dot = new Paint(Paint.ANTI_ALIAS_FLAG);

        MarkBoard(Context c) {
            super(c);
            line.setColor(0x33000000);
            text.setTextSize(Ui.dp(c, 10));
            text.setColor(0xFF000000);
            dot.setColor(0xFFD32F2F);
            setBackgroundColor(0xFFF2F2F2);
            setContentDescription("crosshair board");
        }

        @Override protected void onDraw(Canvas canvas) {
            float d = getResources().getDisplayMetrics().density;
            int w = getWidth(), h = getHeight();
            for (float x = 0; x < w; x += 8 * d) canvas.drawLine(x, 0, x, h, line);
            for (float y = 0; y < h; y += 8 * d) canvas.drawLine(0, y, w, y, line);
            float[][] marks = {{0.1f, 0.15f}, {0.5f, 0.5f}, {0.9f, 0.85f}, {0.25f, 0.75f}, {0.75f, 0.25f}};
            for (float[] mk : marks) {
                float x = w * mk[0], y = h * mk[1];
                canvas.drawCircle(x, y, 4 * d, dot);
                canvas.drawText(Math.round(x) + "," + Math.round(y) + " px = " + Math.round(x / d) + "," + Math.round(y / d) + " dp", Math.min(x + 8 * d, w - 130 * d), y - 8 * d, text);
            }
        }
    }
}
