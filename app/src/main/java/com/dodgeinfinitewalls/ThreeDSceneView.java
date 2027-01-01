package com.dodgeinfinitewalls;

import android.content.Context;
import android.opengl.GLES20;
import android.opengl.GLSurfaceView;
import android.opengl.Matrix;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.util.ArrayList;

final class ThreeDSceneView extends GLSurfaceView {
    private final SceneRenderer sceneRenderer;

    ThreeDSceneView(Context context) {
        super(context);
        setEGLContextClientVersion(2);
        setEGLConfigChooser(8, 8, 8, 8, 16, 0);
        sceneRenderer = new SceneRenderer();
        setRenderer(sceneRenderer);
        setRenderMode(RENDERMODE_CONTINUOUSLY);
        setKeepScreenOn(true);
    }

    void setScene(GameView.SceneFrame frame) {
        sceneRenderer.setScene(frame);
    }

    private static final class SceneRenderer implements GLSurfaceView.Renderer {
        private static final int[] PHASE_STONE = {0xff80502b, 0xff45677a, 0xff63456d, 0xff73321f};
        private static final int[] PHASE_GLOW = {0xffff7a16, 0xff32caff, 0xffdc55ff, 0xffff352b};
        private static final int[] FLOOR_TONES = {0xff59473e, 0xff625047, 0xff514039, 0xff69564b};
        private static final String VERTEX_SHADER =
                "uniform mat4 uModel; uniform mat4 uView; uniform mat4 uProjection;" +
                "uniform mat3 uNormalMatrix; attribute vec3 aPosition; attribute vec3 aNormal;" +
                "uniform vec3 uViewPosition; varying vec3 vWorld; varying vec3 vNormal;" +
                "varying float vDistance;" +
                "void main(){ vec4 world=uModel*vec4(aPosition,1.0); vWorld=world.xyz;" +
                "vNormal=normalize(uNormalMatrix*aNormal); vDistance=length(world.xyz-uViewPosition);" +
                "gl_Position=uProjection*uView*world; }";
        private static final String FRAGMENT_SHADER =
                "precision mediump float; uniform vec4 uColor; uniform vec3 uLightOne;" +
                "uniform vec3 uLightTwo; uniform vec3 uFogColor; uniform float uEmissive;" +
                "uniform vec3 uViewPosition; varying vec3 vWorld; varying vec3 vNormal;" +
                "varying float vDistance;" +
                "void main(){ vec3 n=normalize(vNormal); vec3 v=normalize(uViewPosition-vWorld);" +
                "vec3 l1=normalize(uLightOne-vWorld); vec3 l2=normalize(uLightTwo-vWorld);" +
                "float d1=max(dot(n,l1),0.0)/(1.0+0.035*dot(uLightOne-vWorld,uLightOne-vWorld));" +
                "float d2=max(dot(n,l2),0.0)/(1.0+0.035*dot(uLightTwo-vWorld,uLightTwo-vWorld));" +
                "vec3 h1=normalize(l1+v); vec3 h2=normalize(l2+v);" +
                "float spec=pow(max(dot(n,h1),0.0),24.0)*0.20+pow(max(dot(n,h2),0.0),24.0)*0.14;" +
                "vec3 lit=uColor.rgb*(0.30+0.92*d1+0.68*d2)+vec3(spec)+uColor.rgb*uEmissive;" +
                "float fog=smoothstep(18.0,42.0,vDistance);" +
                "gl_FragColor=vec4(mix(lit,uFogColor,fog),uColor.a); }";

        private volatile GameView.SceneFrame scene;
        private Geometry cube, sphere, cone, toothUp, toothDown;
        private int program;
        private int aPosition, aNormal, uModel, uView, uProjection, uNormalMatrix;
        private int uColor, uViewPosition, uLightOne, uLightTwo, uFogColor, uEmissive;
        private final float[] projection = new float[16];
        private final float[] view = new float[16];
        private final float[] model = new float[16];
        private final float[] inverse = new float[16];
        private final float[] inverseTranspose = new float[16];
        private final float[] normal = new float[9];
        private final float[] viewPosition = new float[3];
        private float width = 1, height = 1;
        private float elapsed;

        void setScene(GameView.SceneFrame frame) {
            scene = frame;
        }

        @Override
        public void onSurfaceCreated(javax.microedition.khronos.opengles.GL10 gl,
                                     javax.microedition.khronos.egl.EGLConfig config) {
            cube = createCube();
            sphere = createSphere(16, 10);
            cone = createCone(12);
            toothUp = createTooth(false);
            toothDown = createTooth(true);
            program = createProgram(VERTEX_SHADER, FRAGMENT_SHADER);
            aPosition = GLES20.glGetAttribLocation(program, "aPosition");
            aNormal = GLES20.glGetAttribLocation(program, "aNormal");
            uModel = GLES20.glGetUniformLocation(program, "uModel");
            uView = GLES20.glGetUniformLocation(program, "uView");
            uProjection = GLES20.glGetUniformLocation(program, "uProjection");
            uNormalMatrix = GLES20.glGetUniformLocation(program, "uNormalMatrix");
            uColor = GLES20.glGetUniformLocation(program, "uColor");
            uViewPosition = GLES20.glGetUniformLocation(program, "uViewPosition");
            uLightOne = GLES20.glGetUniformLocation(program, "uLightOne");
            uLightTwo = GLES20.glGetUniformLocation(program, "uLightTwo");
            uFogColor = GLES20.glGetUniformLocation(program, "uFogColor");
            uEmissive = GLES20.glGetUniformLocation(program, "uEmissive");
            GLES20.glEnable(GLES20.GL_DEPTH_TEST);
            GLES20.glDepthFunc(GLES20.GL_LEQUAL);
            GLES20.glDisable(GLES20.GL_CULL_FACE);
            GLES20.glClearColor(0.035f, 0.023f, 0.018f, 1f);
        }

        @Override
        public void onSurfaceChanged(javax.microedition.khronos.opengles.GL10 gl,
                                     javax.microedition.khronos.egl.EGLConfig config,
                                     int w, int h) {
            width = Math.max(1, w);
            height = Math.max(1, h);
            GLES20.glViewport(0, 0, w, h);
            float aspect = width / height;
            float horizontalFov = 54f;
            float verticalFov = (float)(2f * Math.toDegrees(Math.atan(
                    Math.tan(Math.toRadians(horizontalFov * 0.5f)) / aspect)));
            Matrix.perspectiveM(projection, 0, verticalFov, aspect, 0.08f, 70f);
        }

        @Override
        public void onDrawFrame(javax.microedition.khronos.opengles.GL10 gl) {
            GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT | GLES20.GL_DEPTH_BUFFER_BIT);
            if (program == 0) return;
            GameView.SceneFrame frame = scene;
            elapsed = frame == null ? elapsed + 0.016f : frame.elapsed;
            float cx = frame == null ? 0 : frame.cameraX * 0.95f;
            float cy = frame == null ? 0 : frame.cameraY;
            viewPosition[0] = cx;
            viewPosition[1] = 1.65f - cy * 0.38f;
            viewPosition[2] = 0.05f;
            Matrix.setLookAtM(view, 0, viewPosition[0], viewPosition[1], viewPosition[2],
                    cx, viewPosition[1], 8.0f, 0f, 1f, 0f);
            GLES20.glUseProgram(program);
            GLES20.glUniformMatrix4fv(uView, 1, false, view, 0);
            GLES20.glUniformMatrix4fv(uProjection, 1, false, projection, 0);
            GLES20.glUniform3fv(uViewPosition, 1, viewPosition, 0);
            GLES20.glUniform3f(uLightOne, -2.35f, 3.45f, 3.0f + (float)Math.sin(elapsed * 7f) * 0.12f);
            GLES20.glUniform3f(uLightTwo, 2.35f, 3.15f, 8.0f + (float)Math.cos(elapsed * 6f) * 0.12f);
            GLES20.glUniform3f(uFogColor, 0.075f, 0.047f, 0.035f);
            GLES20.glEnableVertexAttribArray(aPosition);
            GLES20.glEnableVertexAttribArray(aNormal);
            GLES20.glEnable(GLES20.GL_DEPTH_TEST);
            GameView.SceneFrame current = frame == null
                    ? new GameView.SceneFrame("menu", elapsed, 0, 0, 0, 0, new GameView.SceneWall[0])
                    : frame;
            drawCorridor(current);
            for (GameView.SceneWall wall : current.walls) drawWall(wall);
            GLES20.glDisableVertexAttribArray(aPosition);
            GLES20.glDisableVertexAttribArray(aNormal);
        }

        private void drawCorridor(GameView.SceneFrame frame) {
            float scroll = frame.scroll;
            int phase = frame.phase;
            drawBox(0, -0.20f, 18f, 6.6f, 0.38f, 38f, 0xff40332c, 0f);
            drawBox(0, 4.65f, 18f, 6.6f, 0.30f, 38f, 0xff59402b, 0f);
            drawBox(-3.20f, 2.20f, 18f, 0.32f, 4.8f, 38f, 0xff795639, 0f);
            drawBox(3.20f, 2.20f, 18f, 0.32f, 4.8f, 38f, 0xff715036, 0f);

            int glow = PHASE_GLOW[phase];
            drawBox(-2.66f, 0.015f, 18f, 0.13f, 0.045f, 38f, glow, 0.74f);
            drawBox(2.66f, 0.015f, 18f, 0.13f, 0.045f, 38f, glow, 0.74f);
            drawBox(-2.48f, 0.025f, 18f, 0.035f, 0.035f, 38f, 0xffffd68b, 0.35f);
            drawBox(2.48f, 0.025f, 18f, 0.035f, 0.035f, 38f, 0xffffd68b, 0.35f);

            float floorOffset = positiveMod(scroll, 3.2f);
            for (int i = 0; i < 9; i++) {
                float z = 1.8f + i * 3.2f - floorOffset;
                if (z < 0.1f || z > 39f) continue;
                int tile = FLOOR_TONES[(i + (int)(scroll / 3.2f)) & 3];
                drawBox(0, 0.008f, z, 4.85f, 0.025f, 0.045f, 0xff342a25, 0f);
                drawBox(-1.35f, 0.011f, z + 1.5f, 0.035f, 0.025f, 2.8f, 0xff362a24, 0f);
                drawBox(1.35f, 0.011f, z + 1.5f, 0.035f, 0.025f, 2.8f, 0xff362a24, 0f);
                drawBox(0, -0.005f, z + 1.55f, 2.55f, 0.014f, 2.9f, tile, 0f);

                drawBox(-3.025f, 2.15f, z, 0.035f, 0.045f, 3.2f, 0xff493322, 0f);
                drawBox(3.025f, 2.15f, z, 0.035f, 0.045f, 3.2f, 0xff432f22, 0f);
                if ((i & 1) == 0) {
                    drawPillar(-2.86f, z + 0.4f, phase);
                    drawPillar(2.86f, z + 0.4f, phase);
                }
            }

            float torchOffset = positiveMod(scroll, 7.6f);
            for (int i = 0; i < 4; i++) {
                float z = 3.2f + i * 7.6f - torchOffset;
                if (z < 0.6f || z > 23f) continue;
                drawTorch(-2.78f, z, 1, phase);
                drawTorch(2.78f, z, -1, phase);
            }
            drawEmbers(frame);
        }

        private void drawPillar(float x, float z, int phase) {
            int stone = PHASE_STONE[phase];
            drawBox(x, 2.25f, z, 0.29f, 4.45f, 0.44f, darken(stone, 0.74f), 0f);
            drawBox(x, 4.50f, z - 0.02f, 0.40f, 0.16f, 0.52f, lighten(stone, 1.13f), 0f);
            drawBox(x, 0.14f, z - 0.02f, 0.40f, 0.18f, 0.52f, darken(stone, 0.68f), 0f);
            drawBox(x - Math.signum(x) * 0.16f, 2.28f, z - 0.24f, 0.018f, 4.05f, 0.025f,
                    PHASE_GLOW[phase], 0.20f);
        }

        private void drawTorch(float x, float z, int inward, int phase) {
            drawBoxRot(x, 2.05f, z, 0.12f, 0.82f, 0.13f, -inward * 23f, 0xff342018, 0f);
            drawBox(x + inward * 0.10f, 2.48f, z - 0.01f, 0.34f, 0.12f, 0.28f, 0xff211a17, 0f);
            float flicker = 0.94f + (float)Math.sin(elapsed * 18f + z) * 0.06f;
            drawSphere(x + inward * 0.10f, 2.73f, z - 0.08f, 0.30f * flicker, 0xffff6a0a, 0.8f);
            drawCone(x + inward * 0.10f, 2.88f, z - 0.08f, 0.22f, 0.56f * flicker, 0.22f,
                    0xffffa51a, 1.15f);
            drawCone(x + inward * 0.10f, 2.86f, z - 0.16f, 0.12f, 0.37f * flicker, 0.13f,
                    0xfffff0a2, 1.05f);
            drawSphere(x + inward * 0.10f, 2.72f, z - 0.22f, 0.095f, 0xfffffbd3, 0.9f);
        }

        private void drawEmbers(GameView.SceneFrame frame) {
            for (int i = 0; i < 16; i++) {
                float seed = i * 1.618f;
                float z = 0.7f + positiveMod(i * 4.91f - frame.scroll * 0.74f, 34f);
                float x = (float)Math.sin(seed) * 2.58f;
                float y = 0.35f + positiveMod(i * 1.37f + frame.elapsed * (0.32f + (i % 3) * .12f), 3.9f);
                float radius = 0.025f + (i % 3) * 0.009f;
                drawSphere(x, y, z, radius, i % 4 == 0 ? 0xffffd078 : PHASE_GLOW[frame.phase], 0.52f);
            }
        }

        private void drawWall(GameView.SceneWall wall) {
            float z = wall.distance;
            if (z < 0.12f || z > 22f) return;
            int stone = PHASE_STONE[wall.phase];
            int glow = PHASE_GLOW[wall.phase];
            if (z > 15f) {
                drawDistantWall(wall, z, stone, glow);
                return;
            }
            drawBox(0, 2.18f, z + 0.48f, 5.05f, 4.45f, 0.36f, 0xff211811, 0f);
            drawBox(-2.45f, 2.16f, z + 0.18f, 0.18f, 4.38f, 0.45f, darken(stone, 0.56f), 0f);
            drawBox(2.45f, 2.16f, z + 0.18f, 0.18f, 4.38f, 0.45f, darken(stone, 0.56f), 0f);

            if ("jump".equals(wall.hole)) {
                drawBox(0, 0.66f, z, 4.72f, 1.20f, 0.78f, stone, 0f);
                drawBox(0, 1.20f, z - 0.42f, 4.50f, 0.15f, 0.10f, glow, 0.3f);
                if (wall.kind.contains("spikes")) {
                    drawHazardStripe(0, 1.31f, z - 0.40f, 4.75f, 0.20f);
                    for (int i = 0; i < 8; i++) drawCone(-2.0f + i * 0.57f, 1.72f, z - 0.43f,
                            0.43f, 0.78f, 0.36f, 0xffc7d0d5, 0.05f);
                } else if (wall.kind.contains("laser")) {
                    drawBox(0, 1.55f, z - 0.48f, 4.45f, 0.08f, 0.08f, glow, 1.1f);
                    drawBox(0, 1.55f, z - 0.51f, 4.35f, 0.025f, 0.03f, 0xffffffff, 1.0f);
                }
                if (wall.current) drawJumpFrame(z, glow);
            } else if ("duck".equals(wall.hole)) {
                drawBox(0, 3.88f, z, 4.72f, 0.75f, 0.78f, stone, 0f);
                drawBox(0, 3.50f, z - 0.42f, 4.58f, 0.12f, 0.10f, glow, 0.3f);
                if ("spikes_top".equals(wall.kind)) {
                    drawHazardStripe(0, 3.40f, z - 0.41f, 4.65f, 0.17f);
                    for (int i = 0; i < 8; i++) drawCone(-2.0f + i * 0.57f, 2.91f, z - 0.45f,
                            0.42f, 0.82f, 0.36f, 0xffc7d0d5, 0.05f, true);
                } else if ("laser".equals(wall.kind)) {
                    drawBox(0, 2.92f, z - 0.49f, 4.42f, 0.09f, 0.08f, glow, 1.0f);
                    drawBox(0, 2.92f, z - 0.52f, 4.30f, 0.028f, 0.03f, 0xffffffff, 1.0f);
                }
                if (wall.current) drawDuckFrame(z, glow);
            } else {
                float blockX = wall.sliding ? (wall.slideX - 0.5f) * 2.38f
                        : "left".equals(wall.hole) ? 1.19f : -1.19f;
                if ("spikes_side".equals(wall.kind)) {
                    drawSideSpikeWall(blockX, z, stone, glow);
                } else if ("saw".equals(wall.kind)) {
                    drawMonsterColumn(blockX, z, wall.phase, glow);
                    drawSaw(blockX, 2.18f, z - 0.58f, wall.phase, wall.number);
                } else {
                    drawMonsterColumn(blockX, z, wall.phase, glow);
                    if ("laser".equals(wall.kind)) {
                        drawBox(blockX, 2.18f, z - 0.56f, 2.25f, 0.10f, 0.07f, glow, 1.0f);
                        drawBox(blockX, 2.18f, z - 0.59f, 2.16f, 0.025f, 0.025f, 0xffffffff, 1.0f);
                    }
                }
                if (wall.current) drawSideFrame(wall, z, glow);
            }
            drawBox(0, 0.015f, z - 0.22f, 5.08f, 0.035f, 0.55f, 0xff160f0c, 0f);
        }

        private void drawDistantWall(GameView.SceneWall wall, float z, int stone, int glow) {
            drawBox(0, 2.18f, z + 0.45f, 5.05f, 4.45f, 0.34f, 0xff211811, 0f);
            if ("jump".equals(wall.hole)) {
                drawBox(0, 0.66f, z, 4.72f, 1.20f, 0.72f, stone, 0f);
            } else if ("duck".equals(wall.hole)) {
                drawBox(0, 3.88f, z, 4.72f, 0.75f, 0.72f, stone, 0f);
            } else {
                float x = wall.sliding ? (wall.slideX - 0.5f) * 2.38f
                        : "left".equals(wall.hole) ? 1.19f : -1.19f;
                drawBox(x, 2.18f, z, 2.30f, 4.25f, 0.72f, stone, 0f);
                drawBox(x, 2.18f, z - 0.38f, 2.18f, 4.13f, 0.08f, glow, 0.12f);
            }
        }

        private void drawMonsterColumn(float x, float z, int phase, int glow) {
            for (int row = 0; row < 3; row++) drawMonsterBlock(x, 0.70f + row * 1.39f, z, phase, row, glow);
        }

        private void drawMonsterBlock(float x, float y, float z, int phase, int row, int glow) {
            int stone = PHASE_STONE[phase];
            drawBox(x, y, z, 2.30f, 1.34f, 0.72f, darken(stone, 0.55f), 0f);
            drawBox(x, y, z - 0.12f, 2.18f, 1.25f, 0.56f, stone, 0f);
            drawBox(x, y + 0.62f, z - 0.42f, 2.08f, 0.045f, 0.06f, lighten(stone, 1.24f), 0f);
            drawBox(x, y - 0.62f, z - 0.42f, 2.08f, 0.045f, 0.06f, darken(stone, 0.42f), 0f);
            for (int side = -1; side <= 1; side += 2) {
                drawBox(x + side * 0.99f, y, z - 0.42f, 0.045f, 1.20f, 0.06f, darken(stone, 0.52f), 0f);
            }
            for (int eye = -1; eye <= 1; eye += 2) {
                float ex = x + eye * 0.48f;
                drawBox(ex, y + 0.22f, z - 0.47f, 0.67f, 0.34f, 0.10f, 0xff170905, 0f);
                drawBox(ex, y + 0.22f, z - 0.54f, 0.53f, 0.23f, 0.07f, 0xffffa20c, 0.78f);
                drawBox(ex - eye * 0.10f, y + 0.23f, z - 0.59f, 0.13f, 0.13f, 0.04f, 0xfffff6ca, 1.05f);
                drawBoxRot(ex, y + 0.48f, z - 0.51f, 0.83f, 0.16f, 0.11f, eye * -12f, 0xff28120a, 0f);
            }
            drawCone(x, y - 0.01f, z - 0.52f, 0.35f, 0.29f, 0.10f, 0xff362018, 0.02f);
            drawBox(x, y - 0.37f, z - 0.48f, 1.59f, 0.32f, 0.11f, 0xff190503, 0f);
            drawBox(x, y - 0.37f, z - 0.55f, 1.43f, 0.20f, 0.05f,
                    phase == 1 ? 0xff075a8b : phase == 2 ? 0xff731484 : 0xff891c0d, 0.12f);
            for (int tooth = 0; tooth < 5; tooth++) {
                float tx = x - 0.60f + tooth * 0.30f;
                drawTooth(tx, y - 0.31f, z - 0.60f, 0.30f, 0.19f, 0.08f, true, 0xfff0dfc4);
                drawTooth(tx, y - 0.43f, z - 0.60f, 0.30f, 0.17f, 0.08f, false, 0xffd9c6a9);
            }
            drawCrack(x, y, z, row, glow);
        }

        private void drawCrack(float x, float y, float z, int row, int glow) {
            float variation = (row % 2 == 0 ? 1f : -1f);
            drawBoxRot(x - 0.87f, y + 0.10f, z - 0.47f, 0.46f, 0.035f, 0.035f,
                    -24f * variation, glow, 0.82f);
            drawBoxRot(x - 0.74f, y - 0.05f, z - 0.48f, 0.28f, 0.028f, 0.035f,
                    39f * variation, glow, 0.72f);
            drawBoxRot(x + 0.82f, y - 0.08f, z - 0.47f, 0.37f, 0.03f, 0.04f,
                    -30f * variation, glow, 0.78f);
        }

        private void drawSideSpikeWall(float x, float z, int stone, int glow) {
            drawBox(x, 2.18f, z, 2.30f, 4.25f, 0.75f, darken(stone, 0.62f), 0f);
            drawBox(x, 2.18f, z - 0.40f, 2.12f, 4.05f, 0.08f, lighten(stone, 0.88f), 0f);
            drawBox(x, 3.93f, z - 0.47f, 2.20f, 0.12f, 0.08f, glow, 0.65f);
            drawBox(x, 0.43f, z - 0.47f, 2.20f, 0.12f, 0.08f, glow, 0.65f);
            for (int i = 0; i < 7; i++) {
                float y = 0.55f + i * 0.53f;
                drawMesh(cone, x, y, z - 0.55f, 0.42f, 0.55f, 0.46f,
                        x > 0 ? 90f : -90f, 0xffd2d7d9, 0.05f);
            }
            for (int row = 0; row < 5; row++) {
                for (int col = -1; col <= 1; col += 2) {
                    drawSphere(x + col * 0.79f, 0.58f + row * 0.78f, z - 0.49f,
                            0.045f, 0xffc2c9ca, 0.12f);
                }
            }
        }

        private void drawSaw(float x, float y, float z, int phase, int seed) {
            float rotation = elapsed * 210f + seed * 13f;
            drawSphere(x, y, z, 0.51f, 0xff13191e, 0.10f);
            drawSphere(x, y, z - 0.08f, 0.42f, 0xffb7c3ca, 0.08f);
            for (int i = 0; i < 10; i++) {
                drawBoxRot(x, y, z - 0.13f, 0.71f, 0.055f, 0.045f,
                        rotation + i * 36f, 0xffe6edf0, 0.14f);
            }
            drawSphere(x, y, z - 0.17f, 0.17f, PHASE_GLOW[phase], 0.65f);
            drawSphere(x, y, z - 0.22f, 0.07f, 0xff24282a, 0f);
        }

        private void drawSideFrame(GameView.SceneWall wall, float z, int glow) {
            if ("left".equals(wall.hole) || "right".equals(wall.hole)) {
                float hx = wall.sliding ? (wall.slideX >= 0.5f ? -1.19f : 1.19f)
                        : "left".equals(wall.hole) ? -1.19f : 1.19f;
                drawOutline(hx, 2.15f, z - 0.72f, 2.18f, 4.10f, glow);
            }
        }

        private void drawJumpFrame(float z, int glow) {
            drawBox(-2.37f, 2.25f, z - 0.68f, 0.055f, 4.20f, 0.08f, glow, 1.0f);
            drawBox(2.37f, 2.25f, z - 0.68f, 0.055f, 4.20f, 0.08f, glow, 1.0f);
            drawBox(0, 4.32f, z - 0.68f, 4.75f, 0.055f, 0.08f, glow, 1.0f);
        }

        private void drawDuckFrame(float z, int glow) {
            drawBox(-2.37f, 2.05f, z - 0.68f, 0.055f, 3.85f, 0.08f, glow, 1.0f);
            drawBox(2.37f, 2.05f, z - 0.68f, 0.055f, 3.85f, 0.08f, glow, 1.0f);
            drawBox(0, 0.13f, z - 0.68f, 4.75f, 0.055f, 0.08f, glow, 1.0f);
        }

        private void drawOutline(float x, float y, float z, float w, float h, int color) {
            drawBox(x - w / 2, y, z, 0.06f, h, 0.08f, color, 1.0f);
            drawBox(x + w / 2, y, z, 0.06f, h, 0.08f, color, 1.0f);
            drawBox(x, y - h / 2, z, w, 0.06f, 0.08f, color, 1.0f);
            drawBox(x, y + h / 2, z, w, 0.06f, 0.08f, color, 1.0f);
        }

        private void drawHazardStripe(float x, float y, float z, float w, float h) {
            drawBox(x, y, z, w, h, 0.08f, 0xffe5b91e, 0.12f);
            for (int i = -4; i <= 4; i++) {
                drawBoxRot(x + i * 0.48f, y, z - 0.055f, 0.20f, h * 1.15f, 0.025f,
                        -30f, 0xff25201a, 0f);
            }
        }

        private void drawTooth(float x, float y, float z, float w, float h, float d,
                               boolean pointDown, int color) {
            drawMesh(pointDown ? toothDown : toothUp, x, y, z, w, h, d, 0f, color, 0.04f);
        }

        private void drawCone(float x, float y, float z, float w, float h, float d, int color, float emission) {
            drawCone(x, y, z, w, h, d, color, emission, false);
        }

        private void drawCone(float x, float y, float z, float w, float h, float d, int color,
                              float emission, boolean pointDown) {
            drawMesh(cone, x, y, z, w, h, d, pointDown ? 180f : 0f, color, emission);
        }

        private void drawSphere(float x, float y, float z, float radius, int color, float emission) {
            drawMesh(sphere, x, y, z, radius * 2f, radius * 2f, radius * 2f, 0f, color, emission);
        }

        private void drawBox(float x, float y, float z, float sx, float sy, float sz,
                             int color, float emission) {
            drawMesh(cube, x, y, z, sx, sy, sz, 0f, color, emission);
        }

        private void drawBoxRot(float x, float y, float z, float sx, float sy, float sz,
                                float angle, int color, float emission) {
            drawMesh(cube, x, y, z, sx, sy, sz, angle, color, emission);
        }

        private void drawMesh(Geometry geometry, float x, float y, float z,
                              float sx, float sy, float sz, float rotation,
                              int color, float emission) {
            if (geometry == null || sx <= 0 || sy <= 0 || sz <= 0) return;
            Matrix.setIdentityM(model, 0);
            Matrix.translateM(model, 0, x, y, z);
            if (rotation != 0f) Matrix.rotateM(model, 0, rotation, 0f, 0f, 1f);
            Matrix.scaleM(model, 0, sx, sy, sz);
            Matrix.invertM(inverse, 0, model, 0);
            Matrix.transposeM(inverseTranspose, 0, inverse, 0);
            normal[0] = inverseTranspose[0]; normal[1] = inverseTranspose[1]; normal[2] = inverseTranspose[2];
            normal[3] = inverseTranspose[4]; normal[4] = inverseTranspose[5]; normal[5] = inverseTranspose[6];
            normal[6] = inverseTranspose[8]; normal[7] = inverseTranspose[9]; normal[8] = inverseTranspose[10];
            GLES20.glUniformMatrix4fv(uModel, 1, false, model, 0);
            GLES20.glUniformMatrix3fv(uNormalMatrix, 1, false, normal, 0);
            GLES20.glUniform4f(uColor, ColorComponent.red(color), ColorComponent.green(color),
                    ColorComponent.blue(color), ColorComponent.alpha(color));
            GLES20.glUniform1f(uEmissive, emission);
            GLES20.glVertexAttribPointer(aPosition, 3, GLES20.GL_FLOAT, false, 24, geometry.vertices);
            geometry.vertices.position(3);
            GLES20.glVertexAttribPointer(aNormal, 3, GLES20.GL_FLOAT, false, 24, geometry.vertices);
            geometry.vertices.position(0);
            GLES20.glDrawArrays(GLES20.GL_TRIANGLES, 0, geometry.count);
        }

        private int createProgram(String vertexSource, String fragmentSource) {
            int vertex = compileShader(GLES20.GL_VERTEX_SHADER, vertexSource);
            int fragment = compileShader(GLES20.GL_FRAGMENT_SHADER, fragmentSource);
            if (vertex == 0 || fragment == 0) return 0;
            int result = GLES20.glCreateProgram();
            GLES20.glAttachShader(result, vertex);
            GLES20.glAttachShader(result, fragment);
            GLES20.glLinkProgram(result);
            int[] status = new int[1];
            GLES20.glGetProgramiv(result, GLES20.GL_LINK_STATUS, status, 0);
            GLES20.glDeleteShader(vertex);
            GLES20.glDeleteShader(fragment);
            if (status[0] == 0) {
                android.util.Log.e("Dodge3D", GLES20.glGetProgramInfoLog(result));
                GLES20.glDeleteProgram(result);
                return 0;
            }
            return result;
        }

        private int compileShader(int type, String source) {
            int shader = GLES20.glCreateShader(type);
            GLES20.glShaderSource(shader, source);
            GLES20.glCompileShader(shader);
            int[] status = new int[1];
            GLES20.glGetShaderiv(shader, GLES20.GL_COMPILE_STATUS, status, 0);
            if (status[0] == 0) {
                android.util.Log.e("Dodge3D", GLES20.glGetShaderInfoLog(shader));
                GLES20.glDeleteShader(shader);
                return 0;
            }
            return shader;
        }

        private static Geometry createCube() {
            Builder b = new Builder();
            b.face(1,0,0, .5f,-.5f,-.5f, .5f,.5f,-.5f, .5f,.5f,.5f, .5f,-.5f,.5f);
            b.face(-1,0,0, -.5f,-.5f,.5f, -.5f,.5f,.5f, -.5f,.5f,-.5f, -.5f,-.5f,-.5f);
            b.face(0,1,0, -.5f,.5f,-.5f, -.5f,.5f,.5f, .5f,.5f,.5f, .5f,.5f,-.5f);
            b.face(0,-1,0, -.5f,-.5f,.5f, -.5f,-.5f,-.5f, .5f,-.5f,-.5f, .5f,-.5f,.5f);
            b.face(0,0,-1, -.5f,-.5f,-.5f, -.5f,.5f,-.5f, .5f,.5f,-.5f, .5f,-.5f,-.5f);
            b.face(0,0,1, .5f,-.5f,.5f, .5f,.5f,.5f, -.5f,.5f,.5f, -.5f,-.5f,.5f);
            return b.build();
        }

        private static Geometry createTooth(boolean down) {
            Builder b = new Builder();
            float tipY = down ? -0.5f : 0.5f;
            float baseY = -tipY;
            float[] a = {-0.5f, baseY, -0.5f};
            float[] c = {0.5f, baseY, -0.5f};
            float[] d = {0f, tipY, -0.5f};
            b.triangle(a, c, d);
            b.triangle(new float[]{0f,tipY,0.5f}, new float[]{0.5f,baseY,0.5f}, new float[]{-0.5f,baseY,0.5f});
            b.triangle(a, d, new float[]{-0.5f,baseY,0.5f});
            b.triangle(c, new float[]{0.5f,baseY,0.5f}, d);
            b.triangle(d, new float[]{0.5f,baseY,0.5f}, new float[]{-0.5f,baseY,0.5f});
            return b.build();
        }

        private static Geometry createCone(int sides) {
            Builder b = new Builder();
            for (int i = 0; i < sides; i++) {
                double a = 2 * Math.PI * i / sides;
                double d = 2 * Math.PI * (i + 1) / sides;
                float[] baseA = {(float)Math.cos(a) * .5f, -.5f, (float)Math.sin(a) * .5f};
                float[] baseB = {(float)Math.cos(d) * .5f, -.5f, (float)Math.sin(d) * .5f};
                b.triangle(baseA, baseB, new float[]{0f,.5f,0f});
                b.triangle(new float[]{0f,-.5f,0f}, baseB, baseA);
            }
            return b.build();
        }

        private static Geometry createSphere(int sides, int rings) {
            Builder b = new Builder();
            for (int y = 0; y < rings; y++) {
                float v0 = (float)(Math.PI * y / rings);
                float v1 = (float)(Math.PI * (y + 1) / rings);
                for (int x = 0; x < sides; x++) {
                    float u0 = (float)(2 * Math.PI * x / sides);
                    float u1 = (float)(2 * Math.PI * (x + 1) / sides);
                    float[] a = spherePoint(u0, v0);
                    float[] c = spherePoint(u1, v0);
                    float[] d = spherePoint(u1, v1);
                    float[] e = spherePoint(u0, v1);
                    b.triangle(a,c,d);
                    b.triangle(a,d,e);
                }
            }
            return b.build();
        }

        private static float[] spherePoint(float u, float v) {
            float x = (float)(Math.sin(v) * Math.cos(u)) * .5f;
            float y = (float)Math.cos(v) * .5f;
            float z = (float)(Math.sin(v) * Math.sin(u)) * .5f;
            return new float[]{x,y,z};
        }

        private static float positiveMod(float value, float divisor) {
            return (value % divisor + divisor) % divisor;
        }

        private static int darken(int color, float factor) {
            return ColorComponent.rgb((int)(ColorComponent.red(color) * factor),
                    (int)(ColorComponent.green(color) * factor), (int)(ColorComponent.blue(color) * factor));
        }

        private static int lighten(int color, float factor) {
            return ColorComponent.rgb(Math.min(255, (int)(ColorComponent.red(color) * factor)),
                    Math.min(255, (int)(ColorComponent.green(color) * factor)),
                    Math.min(255, (int)(ColorComponent.blue(color) * factor)));
        }
    }

    private static final class Geometry {
        final FloatBuffer vertices;
        final int count;
        Geometry(float[] data) {
            count = data.length / 6;
            vertices = ByteBuffer.allocateDirect(data.length * 4).order(ByteOrder.nativeOrder())
                    .asFloatBuffer();
            vertices.put(data).position(0);
        }
    }

    private static final class Builder {
        private final ArrayList<Float> data = new ArrayList<>();

        void face(float nx, float ny, float nz,
                  float ax, float ay, float az, float bx, float by, float bz,
                  float cx, float cy, float cz, float dx, float dy, float dz) {
            vertex(ax,ay,az,nx,ny,nz); vertex(bx,by,bz,nx,ny,nz); vertex(cx,cy,cz,nx,ny,nz);
            vertex(ax,ay,az,nx,ny,nz); vertex(cx,cy,cz,nx,ny,nz); vertex(dx,dy,dz,nx,ny,nz);
        }

        void triangle(float[] a, float[] b, float[] c) {
            float ux = b[0]-a[0], uy=b[1]-a[1], uz=b[2]-a[2];
            float vx = c[0]-a[0], vy=c[1]-a[1], vz=c[2]-a[2];
            float nx = uy*vz-uz*vy, ny = uz*vx-ux*vz, nz = ux*vy-uy*vx;
            float length = (float)Math.sqrt(nx*nx+ny*ny+nz*nz);
            if (length == 0f) return;
            nx/=length; ny/=length; nz/=length;
            vertex(a[0],a[1],a[2],nx,ny,nz);
            vertex(b[0],b[1],b[2],nx,ny,nz);
            vertex(c[0],c[1],c[2],nx,ny,nz);
        }

        private void vertex(float x,float y,float z,float nx,float ny,float nz) {
            data.add(x); data.add(y); data.add(z); data.add(nx); data.add(ny); data.add(nz);
        }

        Geometry build() {
            float[] values = new float[data.size()];
            for (int i = 0; i < data.size(); i++) values[i] = data.get(i);
            return new Geometry(values);
        }
    }

    private static final class ColorComponent {
        static float red(int color) { return ((color >> 16) & 255) / 255f; }
        static float green(int color) { return ((color >> 8) & 255) / 255f; }
        static float blue(int color) { return (color & 255) / 255f; }
        static float alpha(int color) { return ((color >>> 24) & 255) / 255f; }
        static int rgb(int r, int g, int b) { return 0xff000000 | (r << 16) | (g << 8) | b; }
    }
}
