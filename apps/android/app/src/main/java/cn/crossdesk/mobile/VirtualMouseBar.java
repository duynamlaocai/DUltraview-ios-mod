package cn.crossdesk.mobile;

import android.annotation.SuppressLint;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.InsetDrawable;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Ergonomic PC mouse silhouette with instant drag and auto-shrink when idle. */
@SuppressLint("ViewConstructor")
final class VirtualMouseBar extends LinearLayout {
    static final int WIDTH_DP = 96, HEIGHT_DP = 136;
    final FrameLayout dragHandle;
    final int pointerLift;
    private final Path pointer = new Path();
    private final Path bodyPath = new Path();
    private final Paint pointerPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint bodyFillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint bodyStrokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RemoteMouseInput input;
    private final MobileUi ui;
    private final TextView[] keys = new TextView[3];
    private final Handler idleHandler = new Handler(Looper.getMainLooper());
    private boolean idle = false;
    private final Runnable shrinkTask = () -> {
        if (!idle) {
            idle = true;
            setPivotX(0f);
            setPivotY(0f);
            animate().scaleX(0.62f).scaleY(0.62f).alpha(0.58f).setDuration(450).start();
        }
    };
    private int generation;

    VirtualMouseBar(MobileUi ui, RemoteMouseInput input) {
        super(ui.context);
        this.ui = ui;
        this.input = input;
        setWillNotDraw(false);
        setClipToOutline(false);
        pointerLift = ui.dp(22);
        setOrientation(VERTICAL);

        pointer.moveTo(0, 0);
        pointer.lineTo(1, 16); pointer.lineTo(5, 12);
        pointer.lineTo(9, 19); pointer.lineTo(12, 17);
        pointer.lineTo(8, 10); pointer.lineTo(15, 10);
        pointer.close();

        bodyStrokePaint.setStyle(Paint.Style.STROKE);
        bodyStrokePaint.setStrokeWidth(ui.dp(1.2f));
        bodyStrokePaint.setColor(0xB822D3EE);

        setElevation(ui.dp(8));
        setMotionEventSplittingEnabled(true);

        // Top half: Left click, Scroll wheel, Right click
        LinearLayout row = ui.row();
        row.setPadding(ui.dp(4), ui.dp(6), ui.dp(4), ui.dp(2));
        row.setMotionEventSplittingEnabled(true);
        addView(row, new LayoutParams(LayoutParams.MATCH_PARENT, ui.dp(64)));
        keys[0] = key(L10n.tr("鼠标左键，按住并拖动，松开结束拖拽"), 0);
        keys[1] = key(L10n.tr("鼠标滚轮，上下滑动，可滑出按键范围"), 1);
        keys[2] = key(L10n.tr("鼠标右键，按住并拖动，松开结束拖拽"), 2);
        row.addView(keys[0], new LayoutParams(0, ui.dp(54), 1f));
        row.addView(keys[1], new LayoutParams(ui.dp(22), ui.dp(54)));
        row.addView(keys[2], new LayoutParams(0, ui.dp(54), 1f));

        // Subtle divider seam like a real PC mouse
        View seam = new View(ui.context);
        seam.setBackgroundColor(0x2EFFFFFF);
        LayoutParams seamLp = new LayoutParams(LayoutParams.MATCH_PARENT, ui.dp(1));
        seamLp.leftMargin = ui.dp(8);
        seamLp.rightMargin = ui.dp(8);
        addView(seam, seamLp);

        // Bottom half: large palm rest drag surface
        dragHandle = new FrameLayout(ui.context);
        dragHandle.setContentDescription(L10n.tr("拖动虚拟鼠标"));
        View grip = new View(ui.context);
        grip.setBackground(ui.background(0xA622D3EE, 2));
        dragHandle.addView(grip, new FrameLayout.LayoutParams(ui.dp(24), ui.dp(3), Gravity.CENTER));
        addView(dragHandle, new LayoutParams(LayoutParams.MATCH_PARENT, 0, 1f));

        input.didCancel = this::resetTouches;
        setContentDescription(L10n.tr("虚拟鼠标"));
        scheduleIdle();
    }

    void wakeImmediate() {
        idleHandler.removeCallbacks(shrinkTask);
        if (idle) {
            idle = false;
            animate().cancel();
            setScaleX(1f);
            setScaleY(1f);
            setAlpha(1f);
        }
    }

    void scheduleIdle() {
        idleHandler.removeCallbacks(shrinkTask);
        idleHandler.postDelayed(shrinkTask, 6000);
    }

    void shrinkImmediate() {
        idleHandler.removeCallbacks(shrinkTask);
        if (!idle && getVisibility() == VISIBLE) {
            idle = true;
            setPivotX(0f);
            setPivotY(0f);
            animate().scaleX(0.62f).scaleY(0.62f).alpha(0.58f).setDuration(220).start();
        }
    }

    @Override
    protected void onSizeChanged(int w, int h, int oldw, int oldh) {
        super.onSizeChanged(w, h, oldw, oldh);
        bodyPath.reset();
        float fw = w, fh = h;
        bodyPath.moveTo(fw * 0.5f, 0);
        bodyPath.cubicTo(fw * 0.84f, 0, fw * 0.96f, fh * 0.14f, fw * 0.96f, fh * 0.34f);
        bodyPath.cubicTo(fw * 0.97f, fh * 0.54f, fw * 0.97f, fh * 0.68f, fw * 0.92f, fh * 0.78f);
        bodyPath.cubicTo(fw * 0.86f, fh * 0.93f, fw * 0.70f, fh, fw * 0.50f, fh);
        bodyPath.cubicTo(fw * 0.30f, fh, fw * 0.14f, fh * 0.93f, fw * 0.08f, fh * 0.78f);
        bodyPath.cubicTo(fw * 0.03f, fh * 0.68f, fw * 0.03f, fh * 0.54f, fw * 0.04f, fh * 0.34f);
        bodyPath.cubicTo(fw * 0.04f, fh * 0.14f, fw * 0.16f, 0, fw * 0.50f, 0);
        bodyPath.close();
        bodyFillPaint.setShader(new LinearGradient(0, 0, 0, fh, 0xDB1C2436, 0xEA0E131E, Shader.TileMode.CLAMP));
    }

    @Override
    protected void onDraw(Canvas canvas) {
        canvas.drawPath(bodyPath, bodyFillPaint);
        canvas.drawPath(bodyPath, bodyStrokePaint);
        super.onDraw(canvas);
    }

    void drawPointer(Canvas canvas, float tipX, float tipY) {
        int saved = canvas.save();
        float density = getResources().getDisplayMetrics().density;
        canvas.translate(tipX, tipY);
        canvas.scale(density, density);
        pointerPaint.setStrokeWidth(1.2f);
        pointerPaint.setColor(0xFF0EA5E9);
        pointerPaint.setStyle(Paint.Style.STROKE);
        canvas.drawPath(pointer, pointerPaint);
        pointerPaint.setColor(Color.WHITE);
        pointerPaint.setStyle(Paint.Style.FILL);
        canvas.drawPath(pointer, pointerPaint);
        canvas.restoreToCount(saved);
    }

    @SuppressLint("ClickableViewAccessibility")
    private TextView key(String description, int index) {
        TextView key = index == 1 ? new WheelKey(ui) : new TextView(ui.context);
        key.setGravity(Gravity.CENTER);
        key.setContentDescription(description);
        key.setClickable(true); key.setFocusable(true);
        highlight(key, index, false);
        key.setOnClickListener(v -> {
            if (index == 1) { ((WheelKey) key).advance(ui.dp(10)); input.scroll(-1); }
            else { input.virtualButton(index == 0, true); input.virtualButton(index == 0, false); }
        });
        if (index == 1) {
            key.setAccessibilityDelegate(new View.AccessibilityDelegate() {
                @Override public void onInitializeAccessibilityNodeInfo(View host, android.view.accessibility.AccessibilityNodeInfo info) {
                    super.onInitializeAccessibilityNodeInfo(host, info);
                    info.setScrollable(true);
                    info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD);
                    info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD);
                }
                @Override public boolean performAccessibilityAction(View host, int action, android.os.Bundle args) {
                    if (action == android.view.accessibility.AccessibilityNodeInfo.ACTION_SCROLL_FORWARD || action == android.view.accessibility.AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD) {
                        int direction = action == android.view.accessibility.AccessibilityNodeInfo.ACTION_SCROLL_FORWARD ? -1 : 1;
                        ((WheelKey) key).advance(-direction * ui.dp(10));
                        input.scroll(direction); return true;
                    }
                    return super.performAccessibilityAction(host, action, args);
                }
            });
        }
        key.setOnTouchListener(new View.OnTouchListener() {
            int pointerId = -1, startedGeneration;
            float lastX, lastY, remainder;
            @Override public boolean onTouch(View v, MotionEvent event) {
                int action = event.getActionMasked();
                if (action == MotionEvent.ACTION_DOWN) {
                    wakeImmediate();
                    pointerId = event.getPointerId(0); startedGeneration = generation;
                    lastX = event.getRawX(); lastY = event.getRawY(); remainder = 0;
                    highlight(key, index, true);
                    if (index != 1) input.virtualButton(index == 0, true);
                    return true;
                }
                if (startedGeneration != generation || pointerId == -1) return true;
                if (action == MotionEvent.ACTION_MOVE) {
                    int p = event.findPointerIndex(pointerId);
                    if (p < 0) return true;
                    float x = event.getRawX() + (event.getX(p) - event.getX());
                    float y = event.getRawY() + (event.getY(p) - event.getY());
                    float dx = x - lastX, dy = y - lastY;
                    lastX = x; lastY = y;
                    if (index != 1) { input.drag(dx, dy); return true; }
                    ((WheelKey) key).advance(dy);
                    remainder += dy;
                    float step = ui.dp(10);
                    int ticks = (int) (remainder / step);
                    for (int i = 0; i < Math.min(Math.abs(ticks), 32); i++) input.scroll(ticks > 0 ? -1 : 1);
                    remainder -= ticks * step;
                }
                if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL ||
                    (action == MotionEvent.ACTION_POINTER_UP && event.getPointerId(event.getActionIndex()) == pointerId)) {
                    if (index != 1) input.virtualButton(index == 0, false);
                    pointerId = -1; remainder = 0; highlight(key, index, false);
                    scheduleIdle();
                }
                return true;
            }
        });
        return key;
    }

    private void highlight(TextView key, int index, boolean pressed) {
        key.setPressed(pressed);
        key.setTextColor(pressed ? Color.WHITE : 0xEB7DD3FC);
        GradientDrawable face = ui.background(pressed ? 0xEB0EA5E9 : 0x24FFFFFF, 6);
        float left = ui.dp(index == 0 ? 20 : 6), right = ui.dp(index == 2 ? 20 : 6);
        face.setCornerRadii(new float[]{left, left, right, right, ui.dp(6), ui.dp(6), ui.dp(6), ui.dp(6)});
        int horizontal = ui.dp(index == 1 ? 4 : 1), vertical = ui.dp(index == 1 ? 8 : 2);
        key.setBackground(new InsetDrawable(face, horizontal, vertical, horizontal, vertical));
    }

    void cancelInput() {
        input.releaseAll();
    }

    private void resetTouches() {
        generation++;
        for (int i = 0; i < keys.length; i++) if (keys[i] != null) highlight(keys[i], i, false);
    }

    private static final class WheelKey extends TextView {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path clip = new Path();
        private final float density;
        private float phase = 2;
        WheelKey(MobileUi ui) {
            super(ui.context); density = getResources().getDisplayMetrics().density;
            clip.addRoundRect(new RectF(0, 0, 10, 26), 2, 2, Path.Direction.CW);
        }
        void advance(float distance) {
            phase = (phase + distance / density * .65f) % 5;
            invalidate();
        }
        @Override protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            canvas.save();
            canvas.translate((getWidth() - 10 * density) / 2f, (getHeight() - 26 * density) / 2f);
            canvas.scale(density, density);
            canvas.clipPath(clip);
            paint.setColor(getCurrentTextColor());
            for (int i = -1; i <= 6; i++) {
                float y = i * 5 + phase;
                canvas.drawRect(0, y, 10, y + 1.5f, paint);
            }
            canvas.restore();
        }
    }

    @Override protected void onDetachedFromWindow() {
        idleHandler.removeCallbacks(shrinkTask);
        cancelInput();
        super.onDetachedFromWindow();
    }

    @Override public void onWindowFocusChanged(boolean focused) {
        super.onWindowFocusChanged(focused);
        if (!focused) cancelInput();
    }
}
