package com.dodgeinfinitewalls;

import android.app.Activity;
import android.content.Context;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.os.Build;
import android.os.Bundle;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.view.View;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.widget.FrameLayout;

public final class MainActivity extends Activity implements SensorEventListener {
    private GameView game;
    private ThreeDSceneView scene;
    private SensorManager sensors;
    private Sensor accelerometer;
    private Vibrator vibrator;
    private float baseX = Float.NaN;
    private float baseY = Float.NaN;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        Window window = getWindow();
        window.setStatusBarColor(0xff140c08);
        window.setNavigationBarColor(0xff140c08);
        if (Build.VERSION.SDK_INT >= 30) window.setDecorFitsSystemWindows(false);
        hideSystemBars();
        sensors = (SensorManager) getSystemService(Context.SENSOR_SERVICE);
        accelerometer = sensors == null ? null : sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);
        vibrator = (Vibrator) getSystemService(Context.VIBRATOR_SERVICE);
        FrameLayout root = new FrameLayout(this);
        scene = new ThreeDSceneView(this);
        game = new GameView(this, getSharedPreferences("dodge_native", MODE_PRIVATE), this::vibrate);
        game.setSceneListener(scene::setScene);
        root.addView(scene, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        root.addView(game, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        setContentView(root);
    }

    private void hideSystemBars() {
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController controller = getWindow().getInsetsController();
            if (controller != null) {
                controller.hide(WindowInsets.Type.statusBars() | WindowInsets.Type.navigationBars());
                controller.setSystemBarsBehavior(
                        WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
            }
        } else {
            getWindow().getDecorView().setSystemUiVisibility(
                    View.SYSTEM_UI_FLAG_FULLSCREEN
                            | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                            | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                            | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                            | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                            | View.SYSTEM_UI_FLAG_LAYOUT_STABLE);
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        hideSystemBars();
        if (sensors != null && accelerometer != null) {
            sensors.registerListener(this, accelerometer, SensorManager.SENSOR_DELAY_GAME);
        }
        if (scene != null) scene.onResume();
        if (game != null) game.onResumeGame();
    }

    @Override
    protected void onPause() {
        if (sensors != null) sensors.unregisterListener(this);
        if (game != null) game.onPauseGame();
        if (scene != null) scene.onPause();
        super.onPause();
    }

    @Override
    public void onSensorChanged(SensorEvent event) {
        if (game == null) return;
        if (Float.isNaN(baseX)) {
            baseX = event.values[0];
            baseY = event.values[1];
        }
        game.onTilt(event.values[0] - baseX, event.values[1] - baseY);
    }

    @Override
    public void onAccuracyChanged(Sensor sensor, int accuracy) { }

    private void vibrate() {
        if (vibrator == null || !vibrator.hasVibrator()) return;
        if (Build.VERSION.SDK_INT >= 26) vibrator.vibrate(VibrationEffect.createOneShot(110, 150));
        else vibrator.vibrate(110);
    }

    @Override
    public void onBackPressed() {
        if (game != null && game.handleBack()) return;
        super.onBackPressed();
    }
}
