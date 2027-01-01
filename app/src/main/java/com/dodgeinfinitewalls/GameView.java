package com.dodgeinfinitewalls;

import android.content.Context;
import android.content.SharedPreferences;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RadialGradient;
import android.graphics.RectF;
import android.graphics.Shader;
import android.os.SystemClock;
import android.view.MotionEvent;
import android.view.View;
import android.media.AudioManager;
import android.media.ToneGenerator;

import java.util.ArrayList;
import java.util.Locale;
import java.util.Random;

final class GameView extends View {
    interface HitCallback { void hit(); }

    private static final int GOLD = 0xffffe44d;
    private static final int[] PHASE_COLORS = {0xffff8c24, 0xff36c5ff, 0xffd946ef, 0xffff3b30};
    private static final String[] DIFFICULTIES = {"MUITO FÁCIL", "FÁCIL", "NORMAL", "INSANO"};
    private static final String[] DIFF_KEYS = {"very_easy", "easy", "normal", "insane"};
    private static final float[] SPEEDS = {0.72f, 0.85f, 1f, 1.28f};
    private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint text = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF rect = new RectF();
    private final SharedPreferences prefs;
    private final HitCallback hitCallback;
    private final Random random = new Random();
    private final ArrayList<Wall> walls = new ArrayList<>();
    private final ToneGenerator tone;
    private String state = "menu";
    private String panel = "main";
    private int difficulty = 2, lives = 4, hits, dodged, best, currentIndex, startAtWall = 1;
    private int mode = 0;
    private boolean muted, vibration = true, touchButtons = true, infiniteEasy, gyro, jumping;
    private boolean left, right, duck;
    private float jumpY, jumpVelocity, cameraX, cameraY, worldScroll, elapsed;
    private float lastFrame, touchX, touchY;
    private boolean swiped;
    private int menuScroll;
    private float bannerTime;
    private String message = "";
    private float messageTime;
    private long frameTime;

    private static final class Wall {
        int number, phase;
        float z;
        float slidePhase, slideSpeed = 3.3f, slideX;
        String hole, kind;
        boolean resolved, sliding;
        Wall(int n, int phase, float z, String hole, String kind) {
            this.number = n; this.phase = phase; this.z = z; this.hole = hole; this.kind = kind;
            sliding = "saw".equals(kind) || (n >= 23 && ("left".equals(hole) || "right".equals(hole))
                    && (n <= 50 ? n > 32 || n % 4 == 0 : n % 3 == 0));
            slidePhase = (float)(Math.random() * Math.PI * 2);
            slideX = "left".equals(hole) ? 1 : 0;
        }
    }

    GameView(Context context, SharedPreferences preferences, HitCallback callback) {
        super(context);
        prefs = preferences;
        hitCallback = callback;
        setLayerType(View.LAYER_TYPE_HARDWARE, null);
        difficulty = prefs.getInt("difficulty", 2);
        muted = prefs.getBoolean("muted", false);
        vibration = prefs.getBoolean("vibration", true);
        touchButtons = prefs.getBoolean("buttons", true);
        infiniteEasy = prefs.getBoolean("infiniteEasy", false);
        best = prefs.getInt("best", 0);
        tone = new ToneGenerator(AudioManager.STREAM_MUSIC, 55);
        postInvalidateOnAnimation();
    }

    void onResumeGame() { lastFrame = 0; invalidate(); }
    void onPauseGame() {
        if ("playing".equals(state)) togglePause();
    }
    @Override
    protected void onDetachedFromWindow() {
        tone.release();
        super.onDetachedFromWindow();
    }
    void onTilt(float x, float y) {
        if (!gyro || !"playing".equals(state)) return;
        if (y < -2.7f) setPose("duck");
        else if (x > 2.8f) setPose("left");
        else if (x < -2.8f) setPose("right");
        else { left = right = duck = false; }
    }
    boolean handleBack() {
        if ("playing".equals(state)) { togglePause(); return true; }
        if ("paused".equals(state)) { state = "playing"; return true; }
        if ("menu".equals(state) && !"main".equals(panel)) { panel = "main"; invalidate(); return true; }
        if ("victory".equals(state)) { openMenu(); return true; }
        return false;
    }

    private void saveSettings() {
        prefs.edit().putInt("difficulty", difficulty).putBoolean("muted", muted)
                .putBoolean("vibration", vibration).putBoolean("buttons", touchButtons)
                .putBoolean("infiniteEasy", infiniteEasy).apply();
    }

    private int phaseFor(int wall) {
        if (wall <= 11) return 0;
        if (wall <= 22) return 1;
        if (wall <= 32) return 2;
        if (wall <= 50) return 3;
        return ((wall - 51) / 15) % 4;
    }

    private void generateWalls() {
        walls.clear();
        float z = 6.2f;
        for (int n = 1; n <= 18; n++) {
            if (n > 1) z += phaseFor(n) != phaseFor(n - 1) ? 5.5f : 4.1f;
            walls.add(makeWall(n, z));
        }
    }

    private Wall makeWall(int n, float z) {
        String[] pattern;
        String hole;
        String kind = "totem";
        if (n <= 3) hole = n == 2 ? "right" : "left";
        else if (n <= 11) {
            pattern = new String[]{"left", "right", "jump", "duck", "left", "right"};
            hole = pattern[n % pattern.length];
            if ("jump".equals(hole)) kind = "low_spikes";
            else if (n >= 8 && n % 3 == 0) kind = "spikes_side";
        } else if (n <= 22) {
            pattern = new String[]{"right", "jump", "left", "duck", "left", "right"};
            hole = pattern[n % pattern.length];
            if ("jump".equals(hole)) kind = n % 2 == 0 ? "low_spikes" : "low_laser";
            else if (n % 4 == 0) kind = "duck".equals(hole) ? "spikes_top" : "spikes_side";
            else if (n % 5 == 0) kind = "laser";
        } else if (n <= 32) {
            pattern = new String[]{"left", "right", "jump", "duck"};
            hole = pattern[n % 4];
            kind = "jump".equals(hole) ? "low_spikes" : "duck".equals(hole) ? "spikes_top" : n % 4 == 0 ? "saw" : "totem";
        } else if (n <= 50) {
            pattern = new String[]{"left", "jump", "right", "duck", "right", "left"};
            hole = pattern[n % 6];
            kind = "jump".equals(hole) ? "low_laser" : "duck".equals(hole) ? "spikes_top" : n % 3 == 0 ? "spikes_side" : "laser";
        } else {
            String[] kinds = {"totem", "spikes_side", "spikes_top", "laser", "saw", "low_spikes", "low_laser", "low_totem"};
            String[] holes = {"left", "right", "duck", "jump"};
            kind = kinds[((n - 51) * 3 + (n - 51) / 5) % kinds.length];
            hole = holes[((n - 51) * 2 + (n - 51) / 3) % holes.length];
            if ("spikes_top".equals(kind)) hole = "duck";
            if (kind.startsWith("low_")) hole = "jump";
            if ("spikes_side".equals(kind) || "saw".equals(kind)) hole = n % 2 == 0 ? "left" : "right";
        }
        return new Wall(n, phaseFor(n), z, hole, kind);
    }

    private void start(int wallNum) {
        startAtWall = Math.max(1, wallNum);
        generateWalls();
        while (walls.size() < startAtWall + 16) {
            Wall last = walls.get(walls.size() - 1);
            float z = last.z + (phaseFor(last.number + 1) == last.phase ? 4.1f : 5.5f);
            walls.add(makeWall(last.number + 1, z));
        }
        currentIndex = startAtWall - 1;
        float offset = walls.get(currentIndex).z - 6.2f;
        for (Wall wall : walls) wall.z -= offset;
        lives = 4; hits = 0; dodged = 0;
        left = right = duck = jumping = false;
        jumpY = jumpVelocity = cameraX = cameraY = 0;
        bannerTime = 2.6f;
        state = "playing";
        panel = "main";
        prefs.edit().remove("savedWall").apply();
        invalidate();
    }

    private void saveProgress() {
        prefs.edit().putInt("savedWall", currentIndex + 1).putInt("savedLives", lives)
                .putInt("savedDodged", dodged).putInt("savedHits", hits).apply();
        if (dodged > best) {
            best = dodged;
            prefs.edit().putInt("best", best).apply();
        }
    }

    private void resumeSaved() {
        int wall = prefs.getInt("savedWall", 1);
        if (wall <= 1) { start(1); return; }
        start(wall);
        lives = Math.max(1, Math.min(4, prefs.getInt("savedLives", 4)));
        dodged = prefs.getInt("savedDodged", 0);
        hits = prefs.getInt("savedHits", 0);
    }

    private void finish(boolean won) {
        state = "victory";
        prefs.edit().remove("savedWall").apply();
        if (won && dodged < 50) dodged = 50;
        boolean record = dodged > best;
        if (record) { best = dodged; prefs.edit().putInt("best", best).apply(); }
        message = won ? "VOCÊ CONSEGUIU!" : record ? "NOVO RECORDE!" : "GAME OVER";
        invalidate();
    }

    private void togglePause() {
        if ("playing".equals(state)) state = "paused";
        else if ("paused".equals(state)) state = "playing";
        invalidate();
    }

    private void openMenu() {
        state = "menu"; panel = "main";
        invalidate();
    }

    private void setPose(String pose) {
        left = "left".equals(pose);
        right = "right".equals(pose);
        duck = "duck".equals(pose);
        if ("jump".equals(pose) && !jumping) {
            jumping = true; jumpVelocity = -4.25f;
            left = right = duck = false;
        }
    }

    private String pose() {
        if (left) return "left";
        if (right) return "right";
        if (duck) return "duck";
        return "center";
    }

    private void update(float dt) {
        elapsed += dt;
        if (!"playing".equals(state)) {
            if ("menu".equals(state)) worldScroll += dt * 1.4f;
            return;
        }
        if (jumping) {
            jumpVelocity += 12.8f * dt;
            jumpY += jumpVelocity * dt;
            if (jumpY >= 0) { jumpY = jumpVelocity = 0; jumping = false; }
        }
        float targetX = left ? -0.52f : right ? 0.52f : 0;
        float targetY = duck ? 0.58f : jumping ? jumpY : 0;
        cameraX += (targetX - cameraX) * Math.min(1, dt * 18);
        cameraY += (targetY - cameraY) * Math.min(1, dt * 18);
        if (bannerTime > 0) bannerTime -= dt;
        Wall wall = walls.get(currentIndex);
        float speed = Math.min(5.2f, new float[]{2.35f, 3.15f, 2.95f, 3.75f}[wall.phase] * SPEEDS[difficulty]);
        for (Wall w : walls) {
            w.z -= speed * dt;
            if (w.sliding) {
                w.slideX = (float)Math.sin(elapsed * w.slideSpeed + w.slidePhase) * .5f + .5f;
                w.hole = w.slideX >= .5f ? "left" : "right";
            }
        }
        if (!wall.resolved && wall.z <= 0.82f) {
            wall.resolved = true;
            boolean ok = "jump".equals(wall.hole) ? jumping && jumpY < -0.14f
                    : "duck".equals(wall.hole) ? duck : wall.hole.equals(pose());
            if (ok) dodged++;
            else {
                hits++;
                if (!muted) tone.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 180);
                if (difficulty != 0) lives--;
                if (vibration) hitCallback.hit();
                if (difficulty != 0 && lives <= 0) { finish(false); return; }
            }
            if (ok && !muted) tone.startTone(ToneGenerator.TONE_PROP_ACK, 90);
            left = right = duck = false;
            currentIndex++;
            if (difficulty == 0 && !infiniteEasy && dodged >= 50) { finish(true); return; }
            if (ok) saveProgress();
            while (walls.size() - currentIndex < 16) {
                Wall last = walls.get(walls.size() - 1);
                float nextZ = last.z + (phaseFor(last.number + 1) == last.phase ? 4.1f : 5.5f);
                walls.add(makeWall(last.number + 1, nextZ));
            }
        }
        worldScroll += speed * dt;
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        long now = SystemClock.uptimeMillis();
        float dt = lastFrame == 0 ? 0.016f : Math.min(0.05f, Math.max(0, (now - lastFrame) / 1000f));
        lastFrame = now;
        update(dt);
        drawGame(canvas);
        if (messageTime > 0) messageTime -= dt;
        postInvalidateOnAnimation();
    }

    private void drawGame(Canvas c) {
        float w = getWidth(), h = getHeight();
        c.drawColor(0xff090605);
        p.setShader(new RadialGradient(w / 2, h / 2, h * 0.8f,
                new int[]{0xff241711, 0xff090605}, null, Shader.TileMode.CLAMP));
        c.drawRect(0, 0, w, h, p); p.setShader(null);
        drawCorridor(c, w, h);
        if ("playing".equals(state) || "paused".equals(state)) {
            int end = Math.min(walls.size() - 1, currentIndex + 5);
            for (int i = end; i >= Math.max(0, currentIndex - 1); i--) drawWall(c, walls.get(i), w, h, i == currentIndex);
            drawHud(c, w, h);
            drawTop(c, w);
            if (touchButtons) drawPad(c, w, h);
            if ("paused".equals(state)) drawOverlay(c, w, h, "PAUSADO", "PAREDE " + (currentIndex + 1));
        } else if ("menu".equals(state)) {
            Wall demo = new Wall(1, 0, 6.2f, "left", "totem");
            drawWall(c, demo, w, h, true);
            drawMenu(c, w, h);
        } else if ("paused".equals(state)) drawOverlay(c, w, h, "PAUSADO", "PAREDE " + (currentIndex + 1));
        else if ("victory".equals(state)) drawOverlay(c, w, h, message, "Paredes desviadas: " + dodged + "   Recorde: " + best);
        if (messageTime > 0) drawToast(c, w);
    }

    private void drawCorridor(Canvas c, float w, float h) {
        float cx = w / 2, horizon = h * .45f;
        p.setShader(new LinearGradient(0, 0, 0, h, 0xff05040a, 0xff100a08, Shader.TileMode.CLAMP));
        c.drawRect(0, 0, w, h, p); p.setShader(null);
        Path leftWall = new Path();
        leftWall.moveTo(cx - w * .08f, horizon); leftWall.lineTo(0, h * .14f); leftWall.lineTo(0, h); leftWall.lineTo(cx - w * .15f, h); leftWall.close();
        p.setColor(0xff58381f); c.drawPath(leftWall, p);
        Path rightWall = new Path();
        rightWall.moveTo(cx + w * .08f, horizon); rightWall.lineTo(w, h * .14f); rightWall.lineTo(w, h); rightWall.lineTo(cx + w * .15f, h); rightWall.close();
        p.setColor(0xff634126); c.drawPath(rightWall, p);
        Path floor = new Path();
        floor.moveTo(cx - w * .08f, horizon); floor.lineTo(cx + w * .08f, horizon); floor.lineTo(w, h); floor.lineTo(0, h); floor.close();
        p.setShader(new LinearGradient(0, horizon, 0, h, 0xff322019, 0xff0f0907, Shader.TileMode.CLAMP));
        c.drawPath(floor, p); p.setShader(null);
        p.setColor(0x55ff6b12); p.setStrokeWidth(3);
        c.drawLine(w * .12f, h, cx - w * .07f, horizon, p);
        c.drawLine(w * .88f, h, cx + w * .07f, horizon, p);
        for (int i = 1; i < 8; i++) {
            float t = (i / 8f + worldScroll * .04f) % 1;
            float y = horizon + (h - horizon) * t * t;
            p.setColor(0x405e3e2d); p.setStrokeWidth(1 + t * 3);
            c.drawLine(0, y, w, y, p);
        }
        for (int i = 0; i < 16; i++) {
            float y = (i * 73 + elapsed * 70) % h;
            float x = (i * 113) % (int) Math.max(1, w);
            p.setColor(i % 3 == 0 ? 0xffffa52d : 0x99ffdc90);
            c.drawCircle(x, y, i % 3 == 0 ? 2.3f : 1.2f, p);
        }
    }

    private void drawWall(Canvas c, Wall wall, float w, float h, boolean next) {
        if (wall.z < .2f || wall.z > 20) return;
        float s = Math.min(w * .8f, h * .56f) / wall.z;
        float cx = w / 2 + cameraX * s, cy = h * .455f + cameraY * s;
        float fw = Math.min(w * .86f, s * 2.1f), fh = Math.min(h * .70f, s * 2.76f);
        float l = cx - fw / 2, r = cx + fw / 2, t = cy - fh / 2, b = cy + fh / 2;
        float depth = Math.max(4, fw * .07f);
        p.setColor(0xff1a0a04);
        Path extrusion = new Path(); extrusion.moveTo(r, t); extrusion.lineTo(r + depth, t + depth * .5f);
        extrusion.lineTo(r + depth, b + depth * .5f); extrusion.lineTo(r, b); extrusion.close(); c.drawPath(extrusion, p);
        int base = new int[]{0xffa45c2b, 0xff6a4b30, 0xff683b42, 0xff7c2d1d}[wall.phase];
        p.setShader(new LinearGradient(l, t, r, b, lighten(base), darken(base), Shader.TileMode.CLAMP));
        rect.set(l, t, r, b); c.drawRoundRect(rect, 9, 9, p); p.setShader(null);
        drawStoneSeams(c, l, t, r, b, wall.phase);
        if ("jump".equals(wall.hole)) {
            p.setColor(base); c.drawRect(l, t, r, b - fh * .36f, p);
            if (wall.kind.contains("spikes")) drawTeeth(c, l, b - fh * .42f, r, b - fh * .06f, 7, false);
            else if (wall.kind.contains("laser")) drawLaser(c, l, b - fh * .34f, r, b - fh * .26f, PHASE_COLORS[wall.phase]);
        } else if ("duck".equals(wall.hole)) {
            p.setColor(base); c.drawRect(l, t + fh * .34f, r, b, p);
            if ("spikes_top".equals(wall.kind)) drawTeeth(c, l, t + fh * .12f, r, t + fh * .37f, 7, true);
            else if ("laser".equals(wall.kind)) drawLaser(c, l, t + fh * .30f, r, t + fh * .35f, PHASE_COLORS[wall.phase]);
        } else {
            float holeX = wall.sliding
                    ? l + (1 - wall.slideX) * fw / 2
                    : "left".equals(wall.hole) ? l + fw / 2 : l;
            p.setColor(0x99100502); c.drawRect(holeX, t, holeX + fw / 2, b, p);
            drawMonsterFace(c, holeX, t, fw / 2, fh, wall.phase);
            if (wall.kind.contains("spikes")) drawTeeth(c, holeX, t + fh * .26f, holeX + fw / 2, b - fh * .18f, 5, "left".equals(wall.hole));
            if ("laser".equals(wall.kind)) drawLaser(c, holeX, t + fh * .16f, holeX + fw / 2, b - fh * .16f, PHASE_COLORS[wall.phase]);
        }
        if (next && wall.number <= 50) {
            p.setColor(GOLD); p.setStyle(Paint.Style.STROKE); p.setStrokeWidth(Math.max(2, 6 / wall.z));
            if ("left".equals(wall.hole)) rect.set(l + 4, t + 4, l + fw / 2 - 3, b - 4);
            else if ("right".equals(wall.hole)) rect.set(l + fw / 2 + 3, t + 4, r - 4, b - 4);
            else if ("jump".equals(wall.hole)) rect.set(l + 4, t + 4, r - 4, b - fh * .36f);
            else rect.set(l + 4, t + fh * .34f, r - 4, b - 4);
            c.drawRoundRect(rect, 4, 4, p); p.setStyle(Paint.Style.FILL);
        }
    }

    private void drawStoneSeams(Canvas c, float l, float t, float r, float b, int phase) {
        p.setColor(0x44ffe2ad); p.setStrokeWidth(2);
        for (int i = 1; i < 4; i++) c.drawLine(l, t + (b - t) * i / 4, r, t + (b - t) * i / 4, p);
        c.drawLine(l + (r-l)/2, t, l + (r-l)/2, b, p);
        p.setColor(PHASE_COLORS[phase]); p.setStrokeWidth(3);
        Path crack = new Path(); crack.moveTo(l, t + (b-t)*.24f); crack.lineTo(l+(r-l)*.2f, t+(b-t)*.31f);
        crack.lineTo(l+(r-l)*.17f, t+(b-t)*.39f); crack.lineTo(l+(r-l)*.34f, t+(b-t)*.47f);
        c.drawPath(crack, p);
    }

    private void drawMonsterFace(Canvas c, float x, float y, float w, float h, int phase) {
        float eyeY = y + h * .32f;
        for (int i = 0; i < 2; i++) {
            float ex = x + w * (i == 0 ? .27f : .73f);
            rect.set(ex-w*.16f, eyeY-h*.08f, ex+w*.16f, eyeY+h*.06f);
            p.setColor(0xff250904); c.drawRoundRect(rect, 4, 4, p);
            p.setShader(new LinearGradient(ex, eyeY-h*.05f, ex, eyeY+h*.05f,
                    new int[]{0xffffffd0, 0xffffd21f, 0xffff4c05}, null, Shader.TileMode.CLAMP));
            c.drawRoundRect(rect, 4, 4, p); p.setShader(null);
            p.setColor(Color.WHITE); c.drawRect(ex-w*.04f, eyeY-h*.025f, ex+w*.015f, eyeY+h*.015f, p);
        }
        p.setColor(0xff281007);
        Path brow = new Path(); brow.moveTo(x+w*.02f, eyeY-h*.24f); brow.lineTo(x+w*.48f, eyeY-h*.10f);
        brow.lineTo(x+w*.46f, eyeY+h*.02f); brow.lineTo(x+w*.02f, eyeY-h*.05f); brow.close(); c.drawPath(brow,p);
        Path brow2 = new Path(); brow2.moveTo(x+w*.98f, eyeY-h*.24f); brow2.lineTo(x+w*.52f, eyeY-h*.10f);
        brow2.lineTo(x+w*.54f, eyeY+h*.02f); brow2.lineTo(x+w*.98f, eyeY-h*.05f); brow2.close(); c.drawPath(brow2,p);
        Path nose = new Path(); nose.moveTo(x+w*.5f, eyeY+h*.08f); nose.lineTo(x+w*.62f, eyeY+h*.22f); nose.lineTo(x+w*.38f, eyeY+h*.22f); nose.close();
        p.setColor(0xff3d1a0a); c.drawPath(nose,p);
        float my = y+h*.64f;
        rect.set(x+w*.08f,my,x+w*.92f,y+h*.94f); p.setColor(0xff260501); c.drawRoundRect(rect,5,5,p);
        p.setColor(phase == 1 ? 0xff087db5 : phase == 2 ? 0xff9d1c9f : 0xffb51c10);
        rect.set(x+w*.12f,my+h*.025f,x+w*.88f,y+h*.91f); c.drawRect(rect,p);
        drawTeeth(c,x+w*.12f,my,x+w*.88f,y+h*.91f,5,true);
    }

    private void drawTeeth(Canvas c, float l, float t, float r, float b, int count, boolean down) {
        float tw = (r-l)/count;
        p.setColor(0xffffdba8);
        for (int i=0;i<count;i++) {
            float x=l+i*tw;
            Path tooth = new Path();
            if (down) { tooth.moveTo(x,t); tooth.lineTo(x+tw,t); tooth.lineTo(x+tw*.5f,t+(b-t)*.72f); }
            else { tooth.moveTo(x,b); tooth.lineTo(x+tw,b); tooth.lineTo(x+tw*.5f,b-(b-t)*.72f); }
            tooth.close(); c.drawPath(tooth,p);
        }
    }

    private void drawLaser(Canvas c, float l, float t, float r, float b, int color) {
        p.setColor(color); p.setShadowLayer(14,0,0,color); c.drawRect(l,t,r,b,p); p.clearShadowLayer();
        p.setColor(Color.WHITE); c.drawRect(l,t+(b-t)*.35f,r,t+(b-t)*.65f,p);
    }

    private int lighten(int color) {
        return Color.rgb(Math.min(255,Color.red(color)+55),Math.min(255,Color.green(color)+40),Math.min(255,Color.blue(color)+25));
    }
    private int darken(int color) { return Color.rgb(Color.red(color)/3,Color.green(color)/3,Color.blue(color)/3); }

    private void drawHud(Canvas c, float w, float h) {
        if (bannerTime > 0) {
            outlined(c, "FASE " + (walls.get(currentIndex).phase + 1), w/2, h*.15f, Math.min(34,w*.07f), Color.WHITE);
            outlined(c, walls.get(currentIndex).phase == 0 ? "DESVIE DAS PAREDES!" : "MAIS RÁPIDO!", w/2, h*.20f, Math.min(26,w*.055f), PHASE_COLORS[walls.get(currentIndex).phase]);
        }
        Wall wall = walls.get(Math.min(currentIndex,walls.size()-1));
        if (wall.z < 10 && wall.number <= 50) {
            String command = wall.hole.equals("left") ? "ESQUERDA" : wall.hole.equals("right") ? "DIREITA" : wall.hole.equals("jump") ? "PULA!" : "ABAIXA!";
            outlined(c, command, w/2, h*.55f, Math.min(38,w*.085f), GOLD);
        }
        outlined(c, String.format(Locale.getDefault(),"PAREDE %d / %s",dodged, dodged < 50 || (difficulty==0 && !infiniteEasy) ? "50" : "∞"), w/2,h*.64f,Math.min(25,w*.055f),Color.WHITE);
        rect.set(w*.16f,h*.675f,w*.84f,h*.695f); p.setColor(0xaa100806); c.drawRoundRect(rect,20,20,p);
        rect.right = rect.left + rect.width() * Math.min(1,dodged/50f);
        p.setColor(PHASE_COLORS[wall.phase]); c.drawRoundRect(rect,20,20,p);
    }

    private void drawTop(Canvas c, float w) {
        StringBuilder hearts = new StringBuilder();
        for (int i = 0; i < lives; i++) hearts.append("❤");
        drawButton(c, hearts + " 🧱 " + dodged, 12, 12, Math.min(w*.44f,160), 48);
        drawButton(c, gyro ? "📱✓" : "📱", w-146, 12, 40, 40);
        drawButton(c, muted ? "🔇" : "♫", w-98, 12, 40, 40);
        drawButton(c, "Ⅱ", w-50, 12, 40, 40);
    }

    private void drawPad(Canvas c, float w, float h) {
        float y = h - Math.max(65,h*.13f);
        drawPadButton(c,"⬆\nPULAR",w/2-55,y-52,110,46);
        drawPadButton(c,"⬅\nESQUERDA",w*.12f,y, w*.23f,48);
        drawPadButton(c,"⬇\nABAIXA",w*.385f,y,w*.23f,48);
        drawPadButton(c,"➡\nDIREITA",w*.65f,y,w*.23f,48);
    }

    private void drawPadButton(Canvas c,String label,float x,float y,float width,float height) {
        rect.set(x,y,x+width,y+height); p.setColor(0x99201410); p.setStyle(Paint.Style.FILL); c.drawRoundRect(rect,14,14,p);
        p.setColor(0x99ffffff); p.setStyle(Paint.Style.STROKE); p.setStrokeWidth(2); c.drawRoundRect(rect,14,14,p); p.setStyle(Paint.Style.FILL);
        centered(c,label,x+width/2,y+height/2,Math.min(15,width*.12f),Color.WHITE);
    }

    private void drawMenu(Canvas c, float w, float h) {
        c.drawColor(0x88090000);
        if ("main".equals(panel)) {
            drawButton(c,"🏆 RECORDE: "+best+"     ❤ 4 VIDAS",w*.15f,h*.075f,w*.7f,44);
            outlined(c,"DODGE THE",w/2,h*.18f,Math.min(42,w*.09f),0xfffff3b0);
            outlined(c,"INFINITE WALLS",w/2,h*.235f,Math.min(35,w*.075f),0xfffff3b0);
            centered(c,"Sobreviva às 4 fases e encare mais de 100",w/2,h*.28f,15,0xffffdd8a);
            centered(c,"obstáculos novos sem parar!",w/2,h*.31f,15,0xffffdd8a);
            float dw=w*.22f, gap=w*.012f, x=w*.05f, y=h*.36f;
            for(int i=0;i<4;i++) {
                float bx=x+i*(dw+gap); rect.set(bx,y,bx+dw,y+44); p.setColor(difficulty==i?0xffa15c0c:0xaa150d08); c.drawRoundRect(rect,11,11,p);
                centered(c,DIFFICULTIES[i],bx+dw/2,y+23,Math.min(11,w*.025f),Color.WHITE);
            }
            drawMainButton(c,"▶ JOGAR",w*.18f,h*.44f,w*.64f,56);
            if(prefs.getInt("savedWall",1)>1) drawButton(c,"▶ CONTINUAR",w*.22f,h*.51f,w*.56f,42);
            float ty=h*.60f;
            drawTile(c,"🗺️","FASES",w*.09f,ty,w*.24f);
            drawTile(c,"⚠","OBSTÁCULOS",w*.38f,ty,w*.24f);
            drawTile(c,"⚙","OPÇÕES",w*.67f,ty,w*.24f);
            centered(c,"Android: deslize ou use os botões · Incline para desviar",w/2,h*.72f,12,0xffeeeeee);
        } else if ("stages".equals(panel)) {
            drawPanelTitle(c,w,h,"ESCOLHA A FASE");
            String[] labels={"FASE 1 · Laranja · Paredes 1–11","FASE 2 · Azul · Paredes 12–22","FASE 3 · Roxo · Paredes 23–32","FASE 4 · Vermelho · Paredes 33–50","MODO INFINITO · Onda 1+"};
            for(int i=0;i<labels.length;i++) drawButton(c,labels[i],w*.08f,h*(.30f+i*.095f),w*.84f,58);
            drawButton(c,"VOLTAR",w*.25f,h*.80f,w*.5f,48);
        } else if ("obs".equals(panel)) {
            drawPanelTitle(c,w,h,"OBSTÁCULOS");
            String[] rows={"🗿 Totens de Pedra — desvie para o lado livre","🔩 Espinhos na parede — desvie rápido","⬇ Espinhos no teto — abaixe-se","⚙ Serras deslizantes — movem sem parar","⬆ Obstáculos baixos — pule","⚡ Barreiras de laser — atravesse o espaço livre"};
            for(int i=0;i<rows.length;i++) drawButton(c,rows[i],w*.07f,h*(.29f+i*.085f),w*.86f,54);
            drawButton(c,"VOLTAR",w*.25f,h*.84f,w*.5f,46);
        } else {
            drawPanelTitle(c,w,h,"OPÇÕES");
            drawButton(c,"SOM: "+(muted?"DESLIGADO":"LIGADO"),w*.12f,h*.34f,w*.76f,54);
            drawButton(c,"VIBRAÇÃO: "+(vibration?"LIGADA":"DESLIGADA"),w*.12f,h*.44f,w*.76f,54);
            drawButton(c,"BOTÕES NA TELA: "+(touchButtons?"LIGADOS":"DESLIGADOS"),w*.12f,h*.54f,w*.76f,54);
            drawButton(c,"INFINITO NO MUITO FÁCIL: "+(infiniteEasy?"LIGADO":"DESLIGADO"),w*.12f,h*.64f,w*.76f,54);
            drawButton(c,"INCLINAÇÃO: "+(gyro?"LIGADA":"DESLIGADA"),w*.12f,h*.74f,w*.76f,54);
            drawButton(c,"VOLTAR",w*.25f,h*.84f,w*.5f,46);
        }
    }

    private void drawPanelTitle(Canvas c,float w,float h,String title) {
        rect.set(w*.05f,h*.16f,w*.95f,h*.90f); p.setColor(0xee120a07); c.drawRoundRect(rect,22,22,p);
        outlined(c,title,w/2,h*.23f,Math.min(30,w*.07f),GOLD);
    }
    private void drawTile(Canvas c,String icon,String label,float x,float y,float width) {
        rect.set(x,y,x+width,y+58); p.setColor(0xdd120c0a); c.drawRoundRect(rect,14,14,p);
        centered(c,icon+" "+label,x+width/2,y+30,Math.min(14,width*.15f),Color.WHITE);
    }
    private void drawMainButton(Canvas c,String label,float x,float y,float width,float height) {
        rect.set(x,y,x+width,y+height); p.setShader(new LinearGradient(x,y,x,y+height,0xffffb703,0xfffb8500,Shader.TileMode.CLAMP));
        c.drawRoundRect(rect,18,18,p); p.setShader(null); centered(c,label,x+width/2,y+height/2,22,0xff1a0c04);
    }
    private void drawButton(Canvas c,String label,float x,float y,float width,float height) {
        rect.set(x,y,x+width,y+height); p.setColor(0xdd170e09); c.drawRoundRect(rect,13,13,p);
        p.setColor(0x88ffffff); p.setStyle(Paint.Style.STROKE); p.setStrokeWidth(2); c.drawRoundRect(rect,13,13,p); p.setStyle(Paint.Style.FILL);
        centered(c,label,x+width/2,y+height/2,Math.min(16,height*.31f),Color.WHITE);
    }
    private void drawOverlay(Canvas c,float w,float h,String title,String subtitle) {
        c.drawColor(0xcc100906);
        outlined(c,title,w/2,h*.35f,Math.min(42,w*.10f),0xfffff3b0);
        centered(c,subtitle,w/2,h*.43f,Math.min(18,w*.045f),0xffffdd8a);
        drawMainButton(c,"CONTINUAR",w*.2f,h*.52f,w*.6f,55);
        drawButton(c,"RECOMEÇAR",w*.2f,h*.61f,w*.6f,48);
        drawButton(c,"MENU INICIAL",w*.2f,h*.69f,w*.6f,48);
        if("victory".equals(state)) drawButton(c,"COPIAR RESULTADO",w*.2f,h*.77f,w*.6f,48);
    }

    private void drawToast(Canvas c,float w) {
        rect.set(w*.12f,getHeight()*.08f,w*.88f,getHeight()*.14f); p.setColor(0xdd000000); c.drawRoundRect(rect,20,20,p);
        centered(c,message,w/2,getHeight()*.11f,14,GOLD);
    }
    private void outlined(Canvas c,String value,float x,float y,float size,int color) {
        text.setTypeface(android.graphics.Typeface.create("sans-serif-black",android.graphics.Typeface.BOLD));
        text.setTextSize(size); text.setTextAlign(Paint.Align.CENTER); text.setStrokeJoin(Paint.Join.ROUND);
        text.setStyle(Paint.Style.STROKE); text.setStrokeWidth(Math.max(3,size*.17f)); text.setColor(0xff180a04);
        c.drawText(value,x,y,text); text.setStyle(Paint.Style.FILL); text.setColor(color); c.drawText(value,x,y,text);
    }
    private void centered(Canvas c,String value,float x,float y,float size,int color) {
        text.setTypeface(android.graphics.Typeface.create("sans-serif",android.graphics.Typeface.BOLD));
        text.setTextSize(size); text.setTextAlign(Paint.Align.CENTER); text.setColor(color); text.setStyle(Paint.Style.FILL);
        c.drawText(value,x,y+size*.35f,text);
    }

    @Override
    public boolean onTouchEvent(MotionEvent event) {
        float x=event.getX(), y=event.getY(), w=getWidth(), h=getHeight();
        if(event.getAction()==MotionEvent.ACTION_DOWN) {
            touchX=x; touchY=y; swiped=false; return true;
        }
        if(event.getAction()==MotionEvent.ACTION_MOVE && "playing".equals(state) && !swiped) {
            float dx=x-touchX,dy=y-touchY;
            if(Math.abs(dx)>24||Math.abs(dy)>24) {
                setPose(Math.abs(dy)>Math.abs(dx)?(dy<0?"jump":"duck"):(dx<0?"left":"right"));
                swiped=true;
            }
            return true;
        }
        if(event.getAction()==MotionEvent.ACTION_UP) {
            if("menu".equals(state)) handleMenuTap(x,y,w,h);
            else if("playing".equals(state)) {
                if(!swiped) {
                    if(y<58 && x>w-58) togglePause();
                    else if(y<58 && x>w-108) { muted=!muted; saveSettings(); }
                    else if(y<58 && x>w-158) { gyro=!gyro; message=gyro?"Incline o celular para desviar":"Inclinação desativada"; messageTime=2; }
                    else if(touchButtons && y>=h-Math.max(65,h*.13f)-52 && y<=h-Math.max(65,h*.13f)-6
                            && x>=w/2-55 && x<=w/2+55) setPose("jump");
                    else if(touchButtons && y>=h-Math.max(65,h*.13f) && y<=h-Math.max(65,h*.13f)+48) {
                        if(x<w*.35f) setPose("left"); else if(x>w*.65f) setPose("right"); else setPose("duck");
                    }
                    else setPose(x<w/2?"left":"right");
                }
            } else if("paused".equals(state)) {
                if(y>h*.68f) openMenu(); else if(y>h*.60f) start(startAtWall); else state="playing";
            } else if("victory".equals(state)) {
                if(y>h*.77f) copyResult();
                else if(y>h*.68f) openMenu();
                else start(1);
            }
            invalidate(); return true;
        }
        return true;
    }

    private void handleMenuTap(float x,float y,float w,float h) {
        if(!"main".equals(panel)) {
            if("stages".equals(panel)) {
                if(y<h*.30f || y>h*.79f) panel="main";
                else {
                    int stage = Math.max(0, Math.min(4, (int)((y-h*.30f)/(h*.095f))));
                    int[] starts = {1,12,23,33,51};
                    startAtWall = starts[stage];
                    start(startAtWall);
                }
            } else if("obs".equals(panel)) { if(y>h*.82f) panel="main"; }
            else {
                if(y>h*.82f) panel="main";
                else if(y<h*.42f) muted=!muted;
                else if(y<h*.52f) vibration=!vibration;
                else if(y<h*.62f) touchButtons=!touchButtons;
                else if(y<h*.72f) infiniteEasy=!infiniteEasy;
                else gyro=!gyro;
                saveSettings();
            }
            invalidate(); return;
        }
        if(y>h*.34f&&y<h*.42f) {
            int index=Math.max(0,Math.min(3,(int)((x-w*.05f)/(w*.25f))));
            difficulty=index; saveSettings();
        } else if(y>h*.43f&&y<h*.51f) start(1);
        else if(y>h*.51f&&y<h*.57f&&prefs.getInt("savedWall",1)>1) resumeSaved();
        else if(y>h*.58f&&y<h*.68f) {
            if(x<w*.35f) panel="stages"; else if(x<w*.65f) panel="obs"; else panel="opts";
        }
        invalidate();
    }

    private void copyResult() {
        ClipboardManager clipboard = (ClipboardManager)getContext().getSystemService(Context.CLIPBOARD_SERVICE);
        if (clipboard != null) {
            clipboard.setPrimaryClip(ClipData.newPlainText("Resultado", "Atravessei " + dodged
                    + " paredes no Dodge The Infinite Walls (Recorde: " + best + ")!"));
            message = "Resultado copiado!";
            messageTime = 2.1f;
        }
    }
}
