package app.luminous.core.acrosstime

import android.graphics.Bitmap
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLSurface
import android.opengl.GLES30
import android.opengl.GLUtils
import app.luminous.core.imaging.FilmEngine
import app.luminous.core.imaging.FilmRenderQuality
import app.luminous.core.imaging.ImageOrientationHelper
import app.luminous.core.seasonal.ResolvedSeasonalRenderParameters
import app.luminous.models.FilmProfile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * GPU-accelerated Double Exposure renderer matching iOS DoubleExposureRenderer:
 * linear exposure compensation (-0.45 / -0.55 EV), Screen/Lighten/ExposureBlend,
 * smooth highlight knee compression (0.78), then one FilmStock + seasonal + paper pass.
 */
object DoubleExposureRenderer {
    const val DEFAULT_FIRST_EV = -0.45f
    const val DEFAULT_SECOND_EV = -0.55f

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

uniform sampler2D uFirstTex;
uniform sampler2D uSecondTex;
uniform float uFirstEV;
uniform float uSecondEV;
uniform int uBlendMode; // 0 = screen, 1 = lighten, 2 = exposureBlend

vec3 srgbToLinear(vec3 c) {
    return pow(clamp(c, 0.0, 1.0), vec3(2.2));
}

vec3 linearToSrgb(vec3 c) {
    return pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
}

vec3 compressHighlights(vec3 c) {
    float knee = 0.78;
    float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
    if (luma <= knee) return clamp(c, 0.0, 1.0);
    float excess = (luma - knee) / max(1.0 - knee, 0.001);
    float compressedLuma = knee + (1.0 - knee) * (excess / (1.0 + excess * 0.85));
    return clamp(c * (compressedLuma / max(luma, 0.0001)), 0.0, 1.0);
}

void main() {
    vec3 f = texture(uFirstTex, vUv).rgb;
    vec3 s = texture(uSecondTex, vUv).rgb;

    vec3 fLin = srgbToLinear(f) * pow(2.0, uFirstEV);
    vec3 sLin = srgbToLinear(s) * pow(2.0, uSecondEV);

    vec3 outSrgb;
    if (uBlendMode == 1) {
        outSrgb = max(linearToSrgb(fLin), linearToSrgb(sLin));
    } else if (uBlendMode == 2) {
        vec3 accLin = srgbToLinear(f) * 0.52 + srgbToLinear(s) * 0.52;
        outSrgb = linearToSrgb(accLin);
    } else {
        vec3 a = linearToSrgb(fLin);
        vec3 b = linearToSrgb(sLin);
        outSrgb = 1.0 - (1.0 - a) * (1.0 - b);
    }

    fragColor = vec4(compressHighlights(outSrgb), 1.0);
}
"""

    suspend fun renderBitmap(
        firstBytes: ByteArray,
        secondBytes: ByteArray,
        profile: FilmProfile?,
        seed: Long,
        adjustments: app.luminous.core.imaging.ImageAdjustments = app.luminous.core.imaging.ImageAdjustments(),
        blendMode: DoubleExposureBlendMode = DoubleExposureBlendMode.SCREEN,
        seasonalParams: ResolvedSeasonalRenderParameters? = null,
        isFullResolution: Boolean,
    ): Bitmap? = withContext(Dispatchers.Default) {
        val rawFirst = ImageOrientationHelper.decodeOrientedBitmap(firstBytes) ?: return@withContext null
        val rawSecond = ImageOrientationHelper.decodeOrientedBitmap(secondBytes) ?: run {
            rawFirst.recycle()
            return@withContext null
        }

        val (targetW, targetH) = resolveTargetSize(profile, isFullResolution)
        val alignedFirst = FilmEngine.aspectFillCrop(rawFirst, targetW, targetH)
        val alignedSecond = FilmEngine.aspectFillCrop(rawSecond, targetW, targetH)
        if (alignedFirst !== rawFirst) rawFirst.recycle()
        if (alignedSecond !== rawSecond) rawSecond.recycle()

        val blended = blendOnGpu(alignedFirst, alignedSecond, blendMode) ?: alignedFirst.copy(Bitmap.Config.ARGB_8888, false)
        alignedFirst.recycle()
        alignedSecond.recycle()

        val effectiveProfile = profile ?: if (!adjustments.isIdentity) {
            app.luminous.core.storage.SharedAssetLoader.createOriginalFilmProfile()
        } else {
            return@withContext blended
        }

        val blendedBytes = ByteArrayOutputStream().use { out ->
            blended.compress(Bitmap.CompressFormat.JPEG, 96, out)
            blended.recycle()
            out.toByteArray()
        }

        val quality = if (isFullResolution) {
            FilmRenderQuality.FullResolution(includePaper = true)
        } else {
            FilmRenderQuality.Preview(maxDimension = max(targetW, targetH), includePaper = true)
        }

        FilmEngine.renderBitmap(
            imageBytes = blendedBytes,
            profile = effectiveProfile,
            seed = seed,
            adjustments = adjustments,
            quality = quality,
            seasonalParams = seasonalParams,
        )
    }

    suspend fun renderJpeg(
        firstBytes: ByteArray,
        secondBytes: ByteArray,
        profile: FilmProfile?,
        seed: Long,
        adjustments: app.luminous.core.imaging.ImageAdjustments = app.luminous.core.imaging.ImageAdjustments(),
        blendMode: DoubleExposureBlendMode = DoubleExposureBlendMode.SCREEN,
        seasonalParams: ResolvedSeasonalRenderParameters? = null,
        isFullResolution: Boolean,
    ): ByteArray? = withContext(Dispatchers.Default) {
        val bmp = renderBitmap(
            firstBytes = firstBytes,
            secondBytes = secondBytes,
            profile = profile,
            seed = seed,
            adjustments = adjustments,
            blendMode = blendMode,
            seasonalParams = seasonalParams,
            isFullResolution = isFullResolution,
        ) ?: return@withContext null
        try {
            ByteArrayOutputStream().use { out ->
                bmp.compress(Bitmap.CompressFormat.JPEG, 92, out)
                out.toByteArray()
            }
        } finally {
            bmp.recycle()
        }
    }

    private fun resolveTargetSize(profile: FilmProfile?, isFullResolution: Boolean): Pair<Int, Int> {
        val template = profile?.paperTemplate ?: return if (isFullResolution) 1500 to 2000 else 540 to 720
        if (isFullResolution) return template.imageWidth to template.imageHeight
        val aspect = template.imageWidth.toFloat() / max(template.imageHeight, 1).toFloat()
        val maxDim = 720
        return if (aspect >= 1f) {
            maxDim to (maxDim / aspect).roundToInt().coerceAtLeast(1)
        } else {
            (maxDim * aspect).roundToInt().coerceAtLeast(1) to maxDim
        }
    }

    private fun blendOnGpu(first: Bitmap, second: Bitmap, blendMode: DoubleExposureBlendMode): Bitmap? {
        val width = first.width
        val height = first.height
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
                EGL14.EGL_RENDERABLE_TYPE, 0x0040,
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
            context = EGL14.eglCreateContext(display, config, EGL14.EGL_NO_CONTEXT, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE), 0)
            if (context == EGL14.EGL_NO_CONTEXT) return null

            surface = EGL14.eglCreatePbufferSurface(display, config, intArrayOf(EGL14.EGL_WIDTH, width, EGL14.EGL_HEIGHT, height, EGL14.EGL_NONE), 0)
            if (surface == EGL14.EGL_NO_SURFACE) return null
            if (!EGL14.eglMakeCurrent(display, surface, surface, context)) return null

            val program = createProgram(VERTEX_SHADER, FRAGMENT_SHADER) ?: return null
            val textures = IntArray(2)
            GLES30.glGenTextures(2, textures, 0)

            try {
                uploadTexture(textures[0], first)
                uploadTexture(textures[1], second)

                GLES30.glViewport(0, 0, width, height)
                GLES30.glUseProgram(program)

                val quad = floatArrayOf(-1f, -1f, 0f, 0f, 1f, -1f, 1f, 0f, -1f, 1f, 0f, 1f, 1f, 1f, 1f, 1f)
                val buf: FloatBuffer = ByteBuffer.allocateDirect(quad.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().put(quad)
                buf.position(0)
                GLES30.glEnableVertexAttribArray(0)
                GLES30.glVertexAttribPointer(0, 2, GLES30.GL_FLOAT, false, 16, buf)
                buf.position(2)
                GLES30.glEnableVertexAttribArray(1)
                GLES30.glVertexAttribPointer(1, 2, GLES30.GL_FLOAT, false, 16, buf)

                GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
                GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, textures[0])
                GLES30.glUniform1i(GLES30.glGetUniformLocation(program, "uFirstTex"), 0)

                GLES30.glActiveTexture(GLES30.GL_TEXTURE1)
                GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, textures[1])
                GLES30.glUniform1i(GLES30.glGetUniformLocation(program, "uSecondTex"), 1)

                GLES30.glUniform1f(GLES30.glGetUniformLocation(program, "uFirstEV"), DEFAULT_FIRST_EV)
                GLES30.glUniform1f(GLES30.glGetUniformLocation(program, "uSecondEV"), DEFAULT_SECOND_EV)
                val modeInt = when (blendMode) {
                    DoubleExposureBlendMode.SCREEN -> 0
                    DoubleExposureBlendMode.LIGHTEN -> 1
                    DoubleExposureBlendMode.EXPOSURE_BLEND -> 2
                }
                GLES30.glUniform1i(GLES30.glGetUniformLocation(program, "uBlendMode"), modeInt)

                GLES30.glDrawArrays(GLES30.GL_TRIANGLE_STRIP, 0, 4)

                val pixelBuf = ByteBuffer.allocateDirect(width * height * 4).order(ByteOrder.nativeOrder())
                GLES30.glReadPixels(0, 0, width, height, GLES30.GL_RGBA, GLES30.GL_UNSIGNED_BYTE, pixelBuf)
                pixelBuf.rewind()
                return Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).apply {
                    copyPixelsFromBuffer(pixelBuf)
                }
            } finally {
                GLES30.glDeleteTextures(2, textures, 0)
                GLES30.glDeleteProgram(program)
            }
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

    private fun uploadTexture(texId: Int, bitmap: Bitmap) {
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, texId)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_CLAMP_TO_EDGE)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)
        GLUtils.texImage2D(GLES30.GL_TEXTURE_2D, 0, bitmap, 0)
    }

    private fun createProgram(vsSource: String, fsSource: String): Int? {
        val vs = compileShader(GLES30.GL_VERTEX_SHADER, vsSource) ?: return null
        val fs = compileShader(GLES30.GL_FRAGMENT_SHADER, fsSource) ?: run {
            GLES30.glDeleteShader(vs)
            return null
        }
        val program = GLES30.glCreateProgram()
        GLES30.glAttachShader(program, vs)
        GLES30.glAttachShader(program, fs)
        GLES30.glLinkProgram(program)
        GLES30.glDeleteShader(vs)
        GLES30.glDeleteShader(fs)
        val status = IntArray(1)
        GLES30.glGetProgramiv(program, GLES30.GL_LINK_STATUS, status, 0)
        if (status[0] == 0) {
            GLES30.glDeleteProgram(program)
            return null
        }
        return program
    }

    private fun compileShader(type: Int, src: String): Int? {
        val shader = GLES30.glCreateShader(type)
        GLES30.glShaderSource(shader, src)
        GLES30.glCompileShader(shader)
        val status = IntArray(1)
        GLES30.glGetShaderiv(shader, GLES30.GL_COMPILE_STATUS, status, 0)
        if (status[0] == 0) {
            GLES30.glDeleteShader(shader)
            return null
        }
        return shader
    }
}
