package gg.hydralauncher.mobile.feature.onboarding

import android.content.Context
import android.graphics.SurfaceTexture
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES30
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.view.TextureView
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.FloatState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import kotlin.math.min

internal const val SPLASH_CENTER = 396f / 844f

@Composable
internal fun SplashTunnel(clock: FloatState, modifier: Modifier = Modifier) {
    var view by remember { mutableStateOf<TunnelView?>(null) }
    LaunchedEffect(view) {
        val tunnel = view ?: return@LaunchedEffect
        snapshotFlow { clock.floatValue }.collect { time ->
            if (time in Splash.TUNNEL_START..Splash.GONE) tunnel.show((time - Splash.TUNNEL_START) / 1_000f)
        }
    }
    Box(
        modifier.graphicsLayer {
            val time = clock.floatValue
            alpha = eased(time, Splash.TUNNEL_START, Splash.TUNNEL_FADE, EaseStandard) *
                (1f - eased(time, Splash.END, Splash.TUNNEL_FADE, EaseStandard))
        },
    ) {
        AndroidView(
            factory = { context -> TunnelView(context).also { view = it } },
            modifier = Modifier.fillMaxSize(),
            onRelease = { released ->
                view = null
                released.release()
            },
        )
        Box(
            Modifier.fillMaxSize().drawBehind {
                val background = HydraColors.SurfaceLowest
                drawRect(
                    Brush.radialGradient(
                        0f to background.copy(alpha = 0.95f),
                        70f / 170f to background.copy(alpha = 0.75f),
                        1f to background.copy(alpha = 0f),
                        center = Offset(size.width / 2f, size.height * SPLASH_CENTER),
                        radius = 170.dp.toPx(),
                    ),
                )
                drawRect(background, alpha = 0.25f)
            },
        )
    }
}

private class TunnelView(context: Context) : TextureView(context), TextureView.SurfaceTextureListener {
    private val thread = HandlerThread("onboarding-tunnel").apply { start() }
    private val handler = Handler(thread.looper)
    private val density = resources.displayMetrics.density
    private var renderer: TunnelRenderer? = null

    @Volatile private var seconds = 0f
    private val frame = Runnable { renderer?.draw(seconds) }

    init {
        isOpaque = false
        surfaceTextureListener = this
    }

    fun show(seconds: Float) {
        this.seconds = seconds
        handler.removeCallbacks(frame)
        handler.post(frame)
    }

    fun release() {
        handler.post(::releaseRenderer)
        thread.quitSafely()
    }

    private fun releaseRenderer() {
        renderer?.release()
        renderer = null
    }

    override fun onSurfaceTextureAvailable(surface: SurfaceTexture, width: Int, height: Int) {
        handler.post {
            releaseRenderer()
            renderer = TunnelRenderer.create(surface, width, height, density)
            renderer?.draw(seconds)
        }
    }

    override fun onSurfaceTextureSizeChanged(surface: SurfaceTexture, width: Int, height: Int) {
        handler.post { renderer?.resize(width, height) }
    }

    override fun onSurfaceTextureDestroyed(surface: SurfaceTexture): Boolean = !handler.post {
        releaseRenderer()
        surface.release()
    }

    override fun onSurfaceTextureUpdated(surface: SurfaceTexture) = Unit
}

private class TunnelRenderer(
    private val texture: SurfaceTexture,
    private val density: Float,
    private val display: EGLDisplay,
    private val context: EGLContext,
    private val surface: EGLSurface,
    private val program: Int,
) {
    private val uniforms = listOf("uResolution", "uCenter", "uScale", "uRatio", "uTime", "uReveal", "uDrain")
        .associateWith { GLES30.glGetUniformLocation(program, it) }
    private val size = IntArray(2)
    private var width = 0
    private var height = 0
    private var pixelRatio = min(density, MAX_PIXEL_RATIO)
    private var lastFrame = 0L
    private var slowFrames = 0

    fun resize(width: Int, height: Int) {
        this.width = width
        this.height = height
        texture.setDefaultBufferSize(
            (width * pixelRatio / density).toInt().coerceAtLeast(1),
            (height * pixelRatio / density).toInt().coerceAtLeast(1),
        )
    }

    fun draw(seconds: Float) {
        EGL14.eglQuerySurface(display, surface, EGL14.EGL_WIDTH, size, 0)
        EGL14.eglQuerySurface(display, surface, EGL14.EGL_HEIGHT, size, 1)
        val (w, h) = size
        val grow = (seconds / 1.2f).coerceIn(0f, 1f)
        val drain = ((seconds - DRAIN_START_SECONDS) / DRAIN_SECONDS).coerceIn(0f, 1f)
        GLES30.glViewport(0, 0, w, h)
        GLES30.glUseProgram(program)
        GLES30.glUniform2f(uniforms.getValue("uResolution"), w.toFloat(), h.toFloat())
        GLES30.glUniform2f(uniforms.getValue("uCenter"), 0f, h * (0.5f - SPLASH_CENTER))
        GLES30.glUniform1f(uniforms.getValue("uScale"), min(w, h) / 2f)
        GLES30.glUniform1f(uniforms.getValue("uRatio"), w * density / width)
        GLES30.glUniform1f(uniforms.getValue("uTime"), seconds)
        GLES30.glUniform1f(uniforms.getValue("uReveal"), -1.4f + (1f - (1f - grow) * (1f - grow)) * 7.4f)
        GLES30.glUniform1f(uniforms.getValue("uDrain"), -4f + (1f - (1f - drain) * (1f - drain)) * DRAIN_DEPTH)
        GLES30.glDrawArrays(GLES30.GL_TRIANGLES, 0, 3)
        EGL14.eglSwapBuffers(display, surface)
        lowerResolutionWhenSlow()
    }

    private fun lowerResolutionWhenSlow() {
        val now = SystemClock.uptimeMillis()
        slowFrames = if (lastFrame != 0L && now - lastFrame > SLOW_FRAME_MS) slowFrames + 1 else 0
        lastFrame = now
        if (slowFrames >= SLOW_FRAMES && pixelRatio > MIN_PIXEL_RATIO) {
            slowFrames = 0
            pixelRatio = (pixelRatio / 2f).coerceAtLeast(MIN_PIXEL_RATIO)
            resize(width, height)
        }
    }

    fun release() {
        EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
        EGL14.eglDestroySurface(display, surface)
        EGL14.eglDestroyContext(display, context)
        EGL14.eglReleaseThread()
    }

    companion object {
        private const val MAX_PIXEL_RATIO = 2f
        private const val MIN_PIXEL_RATIO = 0.5f
        private const val SLOW_FRAME_MS = 28L
        private const val SLOW_FRAMES = 4
        private const val DRAIN_START_SECONDS = 1.3f
        private const val DRAIN_SECONDS = (Splash.END - Splash.TUNNEL_START) / 1_000f - DRAIN_START_SECONDS
        private const val DRAIN_DEPTH = 6f

        fun create(texture: SurfaceTexture, width: Int, height: Int, density: Float): TunnelRenderer? {
            val display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
            if (!EGL14.eglInitialize(display, IntArray(1), 0, IntArray(1), 0)) return null
            val configs = arrayOfNulls<EGLConfig>(1)
            val attributes = intArrayOf(
                EGL14.EGL_RENDERABLE_TYPE, EGLExt.EGL_OPENGL_ES3_BIT_KHR,
                EGL14.EGL_RED_SIZE, 8,
                EGL14.EGL_GREEN_SIZE, 8,
                EGL14.EGL_BLUE_SIZE, 8,
                EGL14.EGL_ALPHA_SIZE, 8,
                EGL14.EGL_NONE,
            )
            EGL14.eglChooseConfig(display, attributes, 0, configs, 0, 1, IntArray(1), 0)
            val config = configs[0] ?: return null
            val context = EGL14.eglCreateContext(
                display,
                config,
                EGL14.EGL_NO_CONTEXT,
                intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE),
                0,
            )
            if (context == EGL14.EGL_NO_CONTEXT) return null
            val surface = runCatching {
                EGL14.eglCreateWindowSurface(display, config, texture, intArrayOf(EGL14.EGL_NONE), 0)
            }.getOrNull() ?: EGL14.EGL_NO_SURFACE
            val program = if (EGL14.eglMakeCurrent(display, surface, surface, context)) buildProgram() else 0
            if (program == 0) {
                EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
                if (surface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(display, surface)
                EGL14.eglDestroyContext(display, context)
                return null
            }
            return TunnelRenderer(texture, density, display, context, surface, program).apply { resize(width, height) }
        }

        private fun buildProgram(): Int {
            val vertex = compile(GLES30.GL_VERTEX_SHADER, VERTEX_SHADER)
            val fragment = compile(GLES30.GL_FRAGMENT_SHADER, FRAGMENT_SHADER)
            if (vertex == 0 || fragment == 0) return 0
            val program = GLES30.glCreateProgram()
            GLES30.glAttachShader(program, vertex)
            GLES30.glAttachShader(program, fragment)
            GLES30.glLinkProgram(program)
            val linked = IntArray(1)
            GLES30.glGetProgramiv(program, GLES30.GL_LINK_STATUS, linked, 0)
            return if (linked[0] == GLES30.GL_TRUE) program else 0
        }

        private fun compile(type: Int, source: String): Int {
            val shader = GLES30.glCreateShader(type)
            GLES30.glShaderSource(shader, source)
            GLES30.glCompileShader(shader)
            val compiled = IntArray(1)
            GLES30.glGetShaderiv(shader, GLES30.GL_COMPILE_STATUS, compiled, 0)
            return if (compiled[0] == GLES30.GL_TRUE) shader else 0
        }
    }
}

private const val VERTEX_SHADER = """#version 300 es
void main() {
  gl_Position = vec4(gl_VertexID == 1 ? 3.0 : -1.0, gl_VertexID == 2 ? 3.0 : -1.0, 0.0, 1.0);
}"""

private const val FRAGMENT_SHADER = """#version 300 es
precision highp float;
uniform vec2 uResolution;
uniform vec2 uCenter;
uniform float uScale;
uniform float uRatio;
uniform float uTime;
uniform float uReveal;
uniform float uDrain;
out vec4 outColor;
const float TAU = 6.2831853;
const float COUNT = 48.0;
const float SPACING = 0.4;
const float CHANCE = 0.42;
const float HEAD = 0.071232;
const float TAIL = 0.30912;

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

vec2 bendAt(float depth, float drift) {
  float reach = 1.0 - exp(-max(depth, 0.0) * 0.55);
  return vec2(sin(drift * 0.37 + depth * 0.31), cos(drift * 0.29 + depth * 0.23)) * 0.18 * reach;
}

void main() {
  float time = uTime * 0.09;
  float drift = uTime * 0.25;
  vec2 p = (gl_FragCoord.xy - 0.5 * uResolution - uCenter) / uScale;
  float depth = -log(max(length(p), 1e-5));
  vec2 q = p;
  for (int i = 0; i < 4; i++) {
    q = p - bendAt(depth, drift);
    depth = -log(max(length(q), 1e-5));
  }
  float r = length(q);
  float px = r * uScale;
  float s = atan(q.y, q.x) / TAU - sin(drift * 0.9) * 0.25 / TAU - 0.045 * sin(depth * 1.2 + drift * 0.5);
  float cell = floor(s * COUNT);
  float spacing = TAU * px / COUNT;
  float near = smoothstep(0.55, 1.25, r);
  float lineWidth = 0.78 * uRatio;
  float width = lineWidth * (1.0 + near * 1.2);
  float soft = uRatio * (0.55 + near * 0.9);
  float tight = uRatio * 2.4 * (1.0 + near);
  float wide = tight * 4.5;
  float core = 1.5 * width + 0.35 * uRatio;
  float limit = 0.5 / SPACING;
  float lines = 0.0;
  float glow = 0.0;
  for (int k = -3; k <= 3; k++) {
    float i = cell + float(k);
    float id = mod(i, COUNT);
    float h1 = hash(id);
    float h2 = hash(id + 17.0);
    float h3 = hash(id + 41.0);
    float h4 = hash(id + 73.0);
    float h5 = hash(id + 97.0);
    float center = (i + 0.5 + (h1 - 0.5) * 0.55) / COUNT;
    center += 0.12 * sin(depth * (0.8 + h2 * 0.9) + drift * (0.4 + h3 * 0.5) + h4 * TAU) / COUNT;
    float d = abs(s - center) * TAU * px;
    float revealed = uReveal - h5 * 2.4;
    float drained = uDrain - h5 * 2.4;
    float visible = (1.0 - smoothstep(revealed, revealed + 0.45, depth)) * smoothstep(drained, drained + 0.45, depth);
    float shade = (1.0 + (h3 - 0.5) * 0.9) * visible;
    float reach = 1.0 - smoothstep(spacing * 1.4, spacing * 2.4, d);
    lines += (1.0 - smoothstep(width - soft, width + soft, d)) * shade;
    float x = depth * SPACING - time * 7.0 * (0.55 + h2 * 0.6) + h4 * 7.0;
    float lead = (0.5 - fract(x)) / SPACING;
    float lit = step(hash(id * 3.7 + floor(x) * 13.1), CHANCE);
    float ahead = max(-lead, 0.0) / HEAD;
    float head = exp(-ahead * ahead) * smoothstep(-limit, -limit * 0.8, lead);
    float tail = exp(-max(lead, 0.0) / TAIL) * (1.0 - smoothstep(limit * 0.55, limit, lead));
    float pulse = (lead < 0.0 ? head : tail) * lit;
    float stroke = 1.0 - smoothstep(core - soft, core + soft, d);
    float bloom = (exp(-d / tight) * 0.7 + exp(-d / wide) * 0.18) * 1.2 * reach;
    glow += pulse * (stroke * 1.5 + bloom) * shade;
  }
  float lod = 1.0 - smoothstep(1.2, 4.0, spacing);
  float present = smoothstep(1.5, 4.0, uReveal) * (1.0 - smoothstep(2.0, 4.5, uDrain));
  float average = min(2.0 * lineWidth / max(spacing, 0.001), 1.0) * present;
  lines = mix(lines, average, lod);
  glow = mix(glow, average * 0.6 * CHANCE, lod);
  float rr = r * 0.25;
  float fade = smoothstep(0.0, 0.32, rr) * (1.0 - smoothstep(1.21, 2.2, rr));
  float light = (lines * 0.12 + glow) * 1.15 * fade;
  outColor = vec4(1.0 - exp(-light * 1.4));
}"""
