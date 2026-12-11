package app.luminous.core.imaging

import android.graphics.Bitmap
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLSurface
import android.opengl.GLES30
import android.opengl.GLUtils
import app.luminous.models.FilmProfile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import kotlin.math.max

/**
 * Offscreen OpenGL ES 3.0 renderer implementing Polaroid Classics color response,
 * 5-point tone curve, multi-scale luminance grain, development variation, and vignette.
 */
object FilmGlRenderer {

    private const val VERTEX_SHADER = """#version 300 es
layout(location = 0) in vec2 aPos;
layout(location = 1) in vec2 aUv;
out vec2 vUv;
void main() {
    vUv = aUv;
    gl_Position = vec4(aPos, 0.0, 1.0);
}
"""

    private const val FRAGMENT_SHADER = """#version 300 es
precision highp float;

in vec2 vUv;
out vec4 fragColor;

uniform sampler2D uTexture;
uniform vec2 uResolution;
uniform float uExposure;
uniform float uContrast;
uniform float uSaturation;
uniform float uWarmthKelvin;
uniform vec3 uShadowTint;
uniform vec3 uHighlightTint;
uniform float uCurveX[5];
uniform float uCurveY[5];
uniform float uGrainAmount;
uniform float uGrainScale;
uniform float uDevVariation;
uniform float uEdgeIrregularity;
uniform float uVignetteAmount;
uniform uint uSeed;
uniform int uEnableGrain;
uniform int uEnableDev;

float hash12(vec2 p, uint seed) {
    uvec3 q = uvec3(uint(p.x) ^ seed, uint(p.y) ^ (seed * 0x9E3779B9u), seed ^ 0x85EBCA6Bu);
    q = q * uvec3(0x27d4eb2du, 0x165667b1u, 0x9e3779b1u);
    uint h = q.x ^ q.y ^ q.z;
    h ^= h >> 15u;
    h *= 0x85ebca6bu;
    h ^= h >> 13u;
    return float(h & 0x00FFFFFFu) / float(0x01000000u);
}

float valueNoise(vec2 p, uint seed) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash12(i + vec2(0.0, 0.0), seed);
    float b = hash12(i + vec2(1.0, 0.0), seed);
    float c = hash12(i + vec2(0.0, 1.0), seed);
    float d = hash12(i + vec2(1.0, 1.0), seed);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float evalCurve(float v) {
    float x = clamp(v, 0.0, 1.0);
    for (int i = 0; i < 4; i++) {
        if (x <= uCurveX[i + 1]) {
            float span = max(uCurveX[i + 1] - uCurveX[i], 0.0001);
            float t = (x - uCurveX[i]) / span;
            return mix(uCurveY[i], uCurveY[i + 1], t);
        }
    }
    return uCurveY[4];
}

void main() {
    vec4 tex = texture(uTexture, vUv);
    vec3 rgb = clamp(tex.rgb, 0.0, 1.0);

    // 1. Exposure
    rgb *= pow(2.0, uExposure);
    rgb = clamp(rgb, 0.0, 1.0);

    // 2. Contrast & Saturation
    rgb = clamp((rgb - 0.5) * uContrast + 0.5, 0.0, 1.0);
    float luma = dot(rgb, vec3(0.299, 0.587, 0.114));
    rgb = clamp(mix(vec3(luma), rgb, uSaturation), 0.0, 1.0);

    // 3. Warmth compensation (positive warmthOffsetKelvin warms image)
    float warmthShift = clamp((uWarmthKelvin / 2500.0) * 0.09, -0.25, 0.25);
    rgb.r = clamp(rgb.r + warmthShift, 0.0, 1.0);
    rgb.b = clamp(rgb.b - warmthShift * 0.85, 0.0, 1.0);

    // 4. Shadow & Highlight tint
    float lumaPost = dot(rgb, vec3(0.299, 0.587, 0.114));
    float shadowWeight = 1.0 - smoothstep(0.0, 0.55, lumaPost);
    float highlightWeight = smoothstep(0.45, 1.0, lumaPost);
    rgb = clamp(rgb + uShadowTint * shadowWeight + uHighlightTint * highlightWeight, 0.0, 1.0);

    // 5. Tone Curve
    rgb = vec3(evalCurve(rgb.r), evalCurve(rgb.g), evalCurve(rgb.b));

    // 6. Multi-scale Luminance Grain (matches FilmClassics.metal)
    if (uEnableGrain == 1 && uGrainAmount > 0.001) {
        float l = dot(rgb, vec3(0.299, 0.587, 0.114));
        float midWeight = clamp(1.0 - 2.8 * pow(l - 0.48, 2.0), 0.22, 1.0);
        vec2 gid = vUv * uResolution;
        vec2 pos = gid / max(uGrainScale, 1.0);
        float fine = valueNoise(pos * 1.35, uSeed) - 0.5;
        float med = valueNoise(pos * 0.52 + vec2(17.3, 9.1), uSeed ^ 0x51F15EEDu) - 0.5;
        float grain = (fine * 0.65 + med * 0.35) * uGrainAmount * midWeight * 1.45;
        float chromaR = (hash12(pos, uSeed ^ 0x111u) - 0.5) * uGrainAmount * 0.12;
        float chromaB = (hash12(pos, uSeed ^ 0x222u) - 0.5) * uGrainAmount * 0.12;
        rgb = clamp(rgb + vec3(grain + chromaR, grain, grain + chromaB), 0.0, 1.0);
    }

    // 7. Development Variation & Peel-Apart Edge Irregularity
    if (uEnableDev == 1 && (uDevVariation > 0.001 || uEdgeIrregularity > 0.001)) {
        float n1 = valueNoise(vUv * 3.8, uSeed ^ 0x5A5A1234u);
        float n2 = valueNoise(vUv * 8.5 + vec2(5.2, 3.7), uSeed ^ 0x99887766u);
        float dev = (n1 * 0.65 + n2 * 0.35) - 0.5;
        float lumaShift = dev * uDevVariation * 0.32;
        float warmShift = (n2 - 0.5) * uDevVariation * 0.14;
        rgb += vec3(lumaShift + warmShift, lumaShift, lumaShift - warmShift * 0.8);

        if (uEdgeIrregularity > 0.001) {
            float edgeDist = min(min(vUv.x, 1.0 - vUv.x), min(vUv.y, 1.0 - vUv.y));
            float edgeNoise = valueNoise(vUv * 26.0, uSeed ^ 0x33445566u);
            float borderZone = smoothstep(0.030, 0.0, edgeDist + (edgeNoise - 0.5) * 0.012);
            float soften = borderZone * uEdgeIrregularity * 0.45;
            rgb = mix(rgb, vec3(0.92, 0.90, 0.85), soften * 0.35);
        }
        rgb = clamp(rgb, 0.0, 1.0);
    }

    // 8. Vignette
    if (uVignetteAmount > 0.001) {
        vec2 centered = (vUv - 0.5) * 1.41421356;
        float distSq = dot(centered, centered);
        float vig = clamp(1.0 - distSq * uVignetteAmount * 0.55, 0.0, 1.0);
        rgb *= vig;
    }

    fragColor = vec4(rgb, 1.0);
}
"""

    fun render(
        input: Bitmap,
        profile: FilmProfile,
        seed: Long,
        adjustments: ImageAdjustments,
        isFullResolution: Boolean,
    ): Bitmap? {
        val width = input.width
        val height = input.height
        if (width <= 0 || height <= 0) return null

        var display: EGLDisplay = EGL14.EGL_NO_DISPLAY
        var context: EGLContext = EGL14.EGL_NO_CONTEXT
        var surface: EGLSurface = EGL14.EGL_NO_SURFACE

        try {
            display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
            if (display == EGL14.EGL_NO_DISPLAY) return null
            val version = IntArray(2)
            if (!EGL14.eglInitialize(display, version, 0, version, 1)) return null

            val configAttribs = intArrayOf(
                EGL14.EGL_RENDERABLE_TYPE, 0x0040, // EGL_OPENGL_ES3_BIT_KHR
                EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT,
                EGL14.EGL_RED_SIZE, 8,
                EGL14.EGL_GREEN_SIZE, 8,
                EGL14.EGL_BLUE_SIZE, 8,
                EGL14.EGL_ALPHA_SIZE, 8,
                EGL14.EGL_NONE,
            )
            val configs = arrayOfNulls<EGLConfig>(1)
            val numConfigs = IntArray(1)
            if (!EGL14.eglChooseConfig(display, configAttribs, 0, configs, 0, 1, numConfigs, 0) || numConfigs[0] == 0) {
                return null
            }
            val config = configs[0] ?: return null

            val contextAttribs = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE)
            context = EGL14.eglCreateContext(display, config, EGL14.EGL_NO_CONTEXT, contextAttribs, 0)
            if (context == EGL14.EGL_NO_CONTEXT) return null

            val surfaceAttribs = intArrayOf(
                EGL14.EGL_WIDTH, width,
                EGL14.EGL_HEIGHT, height,
                EGL14.EGL_NONE,
            )
            surface = EGL14.eglCreatePbufferSurface(display, config, surfaceAttribs, 0)
            if (surface == EGL14.EGL_NO_SURFACE) return null

            if (!EGL14.eglMakeCurrent(display, surface, surface, context)) return null

            return drawAndReadPixels(input, width, height, profile, seed, adjustments, isFullResolution)
        } catch (_: Throwable) {
            return null
        } finally {
            if (display != EGL14.EGL_NO_DISPLAY) {
                EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
                if (surface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(display, surface)
                if (context != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(display, context)
                EGL14.eglTerminate(display)
            }
        }
    }

    private fun drawAndReadPixels(
        input: Bitmap,
        width: Int,
        height: Int,
        profile: FilmProfile,
        seed: Long,
        adjustments: ImageAdjustments,
        isFullResolution: Boolean,
    ): Bitmap? {
        val program = createProgram(VERTEX_SHADER, FRAGMENT_SHADER) ?: return null
        val textures = IntArray(1)
        GLES30.glGenTextures(1, textures, 0)
        val texId = textures[0]

        try {
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, texId)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_CLAMP_TO_EDGE)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)
            GLUtils.texImage2D(GLES30.GL_TEXTURE_2D, 0, input, 0)

            GLES30.glViewport(0, 0, width, height)
            GLES30.glUseProgram(program)

            val quad = floatArrayOf(
                -1f, -1f, 0f, 0f,
                1f, -1f, 1f, 0f,
                -1f, 1f, 0f, 1f,
                1f, 1f, 1f, 1f,
            )
            val buffer: FloatBuffer = ByteBuffer.allocateDirect(quad.size * 4)
                .order(ByteOrder.nativeOrder())
                .asFloatBuffer()
                .put(quad)
            buffer.position(0)

            GLES30.glEnableVertexAttribArray(0)
            GLES30.glVertexAttribPointer(0, 2, GLES30.GL_FLOAT, false, 16, buffer)
            buffer.position(2)
            GLES30.glEnableVertexAttribArray(1)
            GLES30.glVertexAttribPointer(1, 2, GLES30.GL_FLOAT, false, 16, buffer)

            GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, texId)
            GLES30.glUniform1i(GLES30.glGetUniformLocation(program, "uTexture"), 0)
            GLES30.glUniform2f(GLES30.glGetUniformLocation(program, "uResolution"), width.toFloat(), height.toFloat())

            GLES30.glUniform1f(GLES30.glGetUniformLocation(program, "uExposure"), adjustments.exposure)
            GLES30.glUniform1f(GLES30.glGetUniformLocation(program, "uContrast"), (profile.contrast * adjustments.contrast).toFloat())
            GLES30.glUniform1f(GLES30.glGetUniformLocation(program, "uSaturation"), (profile.saturation * adjustments.saturation).toFloat())
            GLES30.glUniform1f(
                GLES30.glGetUniformLocation(program, "uWarmthKelvin"),
                (profile.warmthOffsetKelvin + adjustments.warmth * 1000f).toFloat(),
            )

            val sTint = profile.shadowTintRGB
            val hTint = profile.highlightTintRGB
            GLES30.glUniform3f(
                GLES30.glGetUniformLocation(program, "uShadowTint"),
                sTint.getOrElse(0) { 0.0 }.toFloat(),
                sTint.getOrElse(1) { 0.0 }.toFloat(),
                sTint.getOrElse(2) { 0.0 }.toFloat(),
            )
            GLES30.glUniform3f(
                GLES30.glGetUniformLocation(program, "uHighlightTint"),
                hTint.getOrElse(0) { 0.0 }.toFloat(),
                hTint.getOrElse(1) { 0.0 }.toFloat(),
                hTint.getOrElse(2) { 0.0 }.toFloat(),
            )

            val curveX = FloatArray(5) { idx -> profile.toneCurvePoints.getOrNull(idx)?.x?.toFloat() ?: (idx * 0.25f) }
            val curveY = FloatArray(5) { idx -> profile.toneCurvePoints.getOrNull(idx)?.y?.toFloat() ?: (idx * 0.25f) }
            GLES30.glUniform1fv(GLES30.glGetUniformLocation(program, "uCurveX"), 5, curveX, 0)
            GLES30.glUniform1fv(GLES30.glGetUniformLocation(program, "uCurveY"), 5, curveY, 0)

            val resScale = max(width.toFloat() / max(profile.referenceWidth.toFloat(), 1f), 0.2f)
            GLES30.glUniform1f(GLES30.glGetUniformLocation(program, "uGrainAmount"), profile.grainAmount.toFloat())
            GLES30.glUniform1f(GLES30.glGetUniformLocation(program, "uGrainScale"), max(1f, resScale * 1.15f))
            GLES30.glUniform1f(GLES30.glGetUniformLocation(program, "uDevVariation"), profile.developmentVariation.toFloat())
            GLES30.glUniform1f(GLES30.glGetUniformLocation(program, "uEdgeIrregularity"), profile.edgeIrregularity.toFloat())
            GLES30.glUniform1f(GLES30.glGetUniformLocation(program, "uVignetteAmount"), profile.vignetteAmount.toFloat())
            GLES30.glUniform1ui(GLES30.glGetUniformLocation(program, "uSeed"), seed.toInt())
            GLES30.glUniform1i(GLES30.glGetUniformLocation(program, "uEnableGrain"), if (isFullResolution) 1 else 0)
            GLES30.glUniform1i(GLES30.glGetUniformLocation(program, "uEnableDev"), if (isFullResolution) 1 else 0)

            GLES30.glDrawArrays(GLES30.GL_TRIANGLE_STRIP, 0, 4)

            val pixelBuffer = ByteBuffer.allocateDirect(width * height * 4).order(ByteOrder.nativeOrder())
            GLES30.glReadPixels(0, 0, width, height, GLES30.GL_RGBA, GLES30.GL_UNSIGNED_BYTE, pixelBuffer)
            pixelBuffer.rewind()

            val out = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            out.copyPixelsFromBuffer(pixelBuffer)
            return out
        } finally {
            GLES30.glDeleteTextures(1, textures, 0)
            GLES30.glDeleteProgram(program)
        }
    }

    private fun createProgram(vertexSource: String, fragmentSource: String): Int? {
        val vs = compileShader(GLES30.GL_VERTEX_SHADER, vertexSource) ?: return null
        val fs = compileShader(GLES30.GL_FRAGMENT_SHADER, fragmentSource) ?: run {
            GLES30.glDeleteShader(vs)
            return null
        }
        val program = GLES30.glCreateProgram()
        GLES30.glAttachShader(program, vs)
        GLES30.glAttachShader(program, fs)
        GLES30.glLinkProgram(program)
        GLES30.glDeleteShader(vs)
        GLES30.glDeleteShader(fs)
        val linked = IntArray(1)
        GLES30.glGetProgramiv(program, GLES30.GL_LINK_STATUS, linked, 0)
        if (linked[0] == 0) {
            GLES30.glDeleteProgram(program)
            return null
        }
        return program
    }

    private fun compileShader(type: Int, source: String): Int? {
        val shader = GLES30.glCreateShader(type)
        GLES30.glShaderSource(shader, source)
        GLES30.glCompileShader(shader)
        val compiled = IntArray(1)
        GLES30.glGetShaderiv(shader, GLES30.GL_COMPILE_STATUS, compiled, 0)
        if (compiled[0] == 0) {
            GLES30.glDeleteShader(shader)
            return null
        }
        return shader
    }
}
