package app.luminous.core.camera

import android.content.Context
import android.graphics.SurfaceTexture
import android.opengl.GLES11Ext
import android.opengl.GLES30
import android.opengl.GLSurfaceView
import android.opengl.Matrix
import android.util.Size
import android.view.Surface
import androidx.camera.core.Preview
import androidx.camera.core.SurfaceRequest
import androidx.core.content.ContextCompat
import app.luminous.core.storage.SharedAssetLoader
import app.luminous.models.FilmProfile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.concurrent.Executors
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.max

/**
 * Real-time WYSIWYG camera preview surface using OpenGL ES 3.0 external OES texture
 * and the exact color response pipeline from FilmGlRenderer.
 */
class FilmPreviewView(context: Context) : GLSurfaceView(context) {

    private val glCallbackExecutor = Executors.newSingleThreadExecutor()
    private val renderer = FilmPreviewRenderer()

    val surfaceProvider: Preview.SurfaceProvider = Preview.SurfaceProvider { request ->
        renderer.onSurfaceRequested(request)
    }

    init {
        setEGLContextClientVersion(3)
        setRenderer(renderer)
        renderMode = RENDERMODE_WHEN_DIRTY
    }

    fun setFilmProfile(profile: FilmProfile?) {
        if (renderer.filmProfile?.id == profile?.id) return
        renderer.filmProfile = profile
        requestRender()
    }

    override fun onDetachedFromWindow() {
        super.onDetachedFromWindow()
        renderer.releaseSurface()
    }

    private inner class FilmPreviewRenderer : Renderer {
        @Volatile
        var filmProfile: FilmProfile? = null

        private var oesTextureId = 0
        private var surfaceTexture: SurfaceTexture? = null
        private var previewSurface: Surface? = null
        private var programId = 0
        private var vertexBuffer: FloatBuffer? = null

        private var viewWidth = 1
        private var viewHeight = 1
        private var bufferSize = Size(0, 0)
        private var rotationDegrees = 0
        private var pendingRequest: SurfaceRequest? = null

        private val texMatrix = FloatArray(16).apply { Matrix.setIdentityM(this, 0) }
        private val lock = Any()

        override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
            val textures = IntArray(1)
            GLES30.glGenTextures(1, textures, 0)
            oesTextureId = textures[0]

            GLES30.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, oesTextureId)
            GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR)
            GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR)
            GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_CLAMP_TO_EDGE)
            GLES30.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)

            val st = SurfaceTexture(oesTextureId).apply {
                setOnFrameAvailableListener { requestRender() }
            }
            surfaceTexture = st

            programId = createProgram(VERTEX_SHADER, FRAGMENT_SHADER) ?: 0
            val quad = floatArrayOf(
                -1f, -1f, 0f, 0f,
                1f, -1f, 1f, 0f,
                -1f, 1f, 0f, 1f,
                1f, 1f, 1f, 1f,
            )
            vertexBuffer = ByteBuffer.allocateDirect(quad.size * 4)
                .order(ByteOrder.nativeOrder())
                .asFloatBuffer()
                .put(quad)
                .apply { position(0) }

            val req: SurfaceRequest?
            synchronized(lock) {
                req = pendingRequest
                pendingRequest = null
            }
            if (req != null) {
                provideSurfaceInternal(req, st)
            }
        }

        override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
            viewWidth = max(width, 1)
            viewHeight = max(height, 1)
            GLES30.glViewport(0, 0, viewWidth, viewHeight)
            requestRender()
        }

        override fun onDrawFrame(gl: GL10?) {
            val st = surfaceTexture ?: return
            runCatching {
                st.updateTexImage()
                st.getTransformMatrix(texMatrix)
            }.onFailure { return }

            GLES30.glClearColor(0.05f, 0.05f, 0.05f, 1f)
            GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT)

            val prog = programId
            val vb = vertexBuffer ?: return
            if (prog == 0) return

            GLES30.glUseProgram(prog)

            vb.position(0)
            GLES30.glEnableVertexAttribArray(0)
            GLES30.glVertexAttribPointer(0, 2, GLES30.GL_FLOAT, false, 16, vb)
            vb.position(2)
            GLES30.glEnableVertexAttribArray(1)
            GLES30.glVertexAttribPointer(1, 2, GLES30.GL_FLOAT, false, 16, vb)

            val (cropX, cropY) = computeFillCenterCrop()
            GLES30.glUniform2f(GLES30.glGetUniformLocation(prog, "uCropScale"), cropX, cropY)
            GLES30.glUniformMatrix4fv(GLES30.glGetUniformLocation(prog, "uTexMatrix"), 1, false, texMatrix, 0)

            GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
            GLES30.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, oesTextureId)
            GLES30.glUniform1i(GLES30.glGetUniformLocation(prog, "uTexture"), 0)

            val p = filmProfile
            if (p != null && p.id != SharedAssetLoader.ORIGINAL_FILM_ID) {
                GLES30.glUniform1i(GLES30.glGetUniformLocation(prog, "uHasProfile"), 1)
                GLES30.glUniform1f(GLES30.glGetUniformLocation(prog, "uContrast"), p.contrast.toFloat())
                GLES30.glUniform1f(GLES30.glGetUniformLocation(prog, "uSaturation"), p.saturation.toFloat())
                GLES30.glUniform1f(GLES30.glGetUniformLocation(prog, "uWarmthKelvin"), p.warmthOffsetKelvin.toFloat())

                val sTint = p.shadowTintRGB
                val hTint = p.highlightTintRGB
                GLES30.glUniform3f(
                    GLES30.glGetUniformLocation(prog, "uShadowTint"),
                    sTint.getOrElse(0) { 0.0 }.toFloat(),
                    sTint.getOrElse(1) { 0.0 }.toFloat(),
                    sTint.getOrElse(2) { 0.0 }.toFloat(),
                )
                GLES30.glUniform3f(
                    GLES30.glGetUniformLocation(prog, "uHighlightTint"),
                    hTint.getOrElse(0) { 0.0 }.toFloat(),
                    hTint.getOrElse(1) { 0.0 }.toFloat(),
                    hTint.getOrElse(2) { 0.0 }.toFloat(),
                )
                val curveX = FloatArray(5) { idx -> p.toneCurvePoints.getOrNull(idx)?.x?.toFloat() ?: (idx * 0.25f) }
                val curveY = FloatArray(5) { idx -> p.toneCurvePoints.getOrNull(idx)?.y?.toFloat() ?: (idx * 0.25f) }
                GLES30.glUniform1fv(GLES30.glGetUniformLocation(prog, "uCurveX"), 5, curveX, 0)
                GLES30.glUniform1fv(GLES30.glGetUniformLocation(prog, "uCurveY"), 5, curveY, 0)
                GLES30.glUniform1f(GLES30.glGetUniformLocation(prog, "uVignetteAmount"), p.vignetteAmount.toFloat())
            } else {
                GLES30.glUniform1i(GLES30.glGetUniformLocation(prog, "uHasProfile"), 0)
            }

            GLES30.glDrawArrays(GLES30.GL_TRIANGLE_STRIP, 0, 4)
        }

        fun onSurfaceRequested(request: SurfaceRequest) {
            bufferSize = request.resolution
            request.setTransformationInfoListener(ContextCompat.getMainExecutor(context)) { info ->
                rotationDegrees = info.rotationDegrees
                requestRender()
            }
            val st = surfaceTexture
            if (st != null) {
                provideSurfaceInternal(request, st)
            } else {
                synchronized(lock) {
                    pendingRequest = request
                }
            }
        }

        private fun provideSurfaceInternal(request: SurfaceRequest, st: SurfaceTexture) {
            st.setDefaultBufferSize(request.resolution.width, request.resolution.height)
            previewSurface?.release()
            val surface = Surface(st)
            previewSurface = surface
            request.provideSurface(surface, glCallbackExecutor) {
                if (previewSurface === surface) {
                    previewSurface = null
                }
                surface.release()
            }
        }

        fun releaseSurface() {
            synchronized(lock) {
                pendingRequest = null
            }
            previewSurface?.release()
            previewSurface = null
            surfaceTexture?.release()
            surfaceTexture = null
        }

        private fun computeFillCenterCrop(): Pair<Float, Float> {
            val bw = bufferSize.width.toFloat()
            val bh = bufferSize.height.toFloat()
            if (bw <= 0f || bh <= 0f || viewWidth <= 0 || viewHeight <= 0) return 1f to 1f
            val rotated = (rotationDegrees == 90 || rotationDegrees == 270)
            val dispW = if (rotated) bh else bw
            val dispH = if (rotated) bw else bh
            val displayAspect = dispW / dispH
            val viewAspect = viewWidth.toFloat() / viewHeight.toFloat()
            return if (displayAspect > viewAspect) {
                (viewAspect / displayAspect) to 1f
            } else {
                1f to (displayAspect / viewAspect)
            }
        }

        private fun createProgram(vertexSource: String, fragmentSource: String): Int? {
            val vs = compileShader(GLES30.GL_VERTEX_SHADER, vertexSource) ?: return null
            val fs = compileShader(GLES30.GL_FRAGMENT_SHADER, fragmentSource) ?: run {
                GLES30.glDeleteShader(vs)
                return null
            }
            val prog = GLES30.glCreateProgram()
            GLES30.glAttachShader(prog, vs)
            GLES30.glAttachShader(prog, fs)
            GLES30.glLinkProgram(prog)
            GLES30.glDeleteShader(vs)
            GLES30.glDeleteShader(fs)
            val status = IntArray(1)
            GLES30.glGetProgramiv(prog, GLES30.GL_LINK_STATUS, status, 0)
            if (status[0] == 0) {
                GLES30.glDeleteProgram(prog)
                return null
            }
            return prog
        }

        private fun compileShader(type: Int, source: String): Int? {
            val shader = GLES30.glCreateShader(type)
            GLES30.glShaderSource(shader, source)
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

    private companion object {
        const val VERTEX_SHADER = """#version 300 es
layout(location = 0) in vec2 aPos;
layout(location = 1) in vec2 aUv;
uniform vec2 uCropScale;
uniform mat4 uTexMatrix;
out vec2 vTexUv;
out vec2 vScreenUv;
void main() {
    vec2 cropped = (aUv - 0.5) * uCropScale + 0.5;
    vTexUv = (uTexMatrix * vec4(cropped, 0.0, 1.0)).xy;
    vScreenUv = aUv;
    gl_Position = vec4(aPos, 0.0, 1.0);
}
"""

        const val FRAGMENT_SHADER = """#version 300 es
#extension GL_OES_EGL_image_external_essl3 : require
precision highp float;

in vec2 vTexUv;
in vec2 vScreenUv;
out vec4 fragColor;

uniform samplerExternalOES uTexture;
uniform int uHasProfile;
uniform float uContrast;
uniform float uSaturation;
uniform float uWarmthKelvin;
uniform vec3 uShadowTint;
uniform vec3 uHighlightTint;
uniform float uCurveX[5];
uniform float uCurveY[5];
uniform float uVignetteAmount;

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
    vec3 rgb = clamp(texture(uTexture, vTexUv).rgb, 0.0, 1.0);
    if (uHasProfile == 1) {
        rgb = clamp((rgb - 0.5) * uContrast + 0.5, 0.0, 1.0);
        float luma = dot(rgb, vec3(0.299, 0.587, 0.114));
        rgb = clamp(mix(vec3(luma), rgb, uSaturation), 0.0, 1.0);

        float warmthShift = clamp((uWarmthKelvin / 2500.0) * 0.09, -0.25, 0.25);
        rgb.r = clamp(rgb.r + warmthShift, 0.0, 1.0);
        rgb.b = clamp(rgb.b - warmthShift * 0.85, 0.0, 1.0);

        float lumaPost = dot(rgb, vec3(0.299, 0.587, 0.114));
        float shadowWeight = 1.0 - smoothstep(0.0, 0.55, lumaPost);
        float highlightWeight = smoothstep(0.45, 1.0, lumaPost);
        rgb = clamp(rgb + uShadowTint * shadowWeight + uHighlightTint * highlightWeight, 0.0, 1.0);

        rgb = vec3(evalCurve(rgb.r), evalCurve(rgb.g), evalCurve(rgb.b));

        if (uVignetteAmount > 0.001) {
            vec2 centered = (vScreenUv - 0.5) * 1.41421356;
            float distSq = dot(centered, centered);
            float vig = clamp(1.0 - distSq * uVignetteAmount * 0.55, 0.0, 1.0);
            rgb *= vig;
        }
    }
    fragColor = vec4(rgb, 1.0);
}
"""
    }
}
