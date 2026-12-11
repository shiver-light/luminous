package app.luminous.features.journal

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.annotation.RawRes
import app.luminous.R

enum class TimeExceptionSound(@RawRes val rawResId: Int) {
    TICK(R.raw.easter_egg_tick),
    DEEP_TICK(R.raw.easter_egg_deep_tick),
    CLOCKWORK(R.raw.easter_egg_clockwork),
    CLOCKWORK_RELEASE(R.raw.easter_egg_clockwork_release),
    RELEASE(R.raw.easter_egg_release),
}

enum class TimeExceptionHaptic {
    NONE,
    LIGHT,
    MEDIUM,
    SOFT,
}

data class TimeExceptionFeedback(
    val sound: TimeExceptionSound,
    val rotationDegrees: Float,
    val offsetDp: Float,
    val durationMs: Int,
    val haptic: TimeExceptionHaptic,
) {
    companion object {
        fun forTap(count: Int): TimeExceptionFeedback? = when (count) {
            in 1..5 -> TimeExceptionFeedback(TimeExceptionSound.TICK, 0f, 0f, 0, TimeExceptionHaptic.NONE)
            6 -> TimeExceptionFeedback(TimeExceptionSound.DEEP_TICK, 0f, 0f, 0, TimeExceptionHaptic.NONE)
            7 -> TimeExceptionFeedback(TimeExceptionSound.DEEP_TICK, 1.5f, 1f, 180, TimeExceptionHaptic.LIGHT)
            8 -> TimeExceptionFeedback(TimeExceptionSound.CLOCKWORK, 3f, 2.5f, 260, TimeExceptionHaptic.LIGHT)
            9 -> TimeExceptionFeedback(TimeExceptionSound.CLOCKWORK_RELEASE, 5f, 4f, 360, TimeExceptionHaptic.MEDIUM)
            10 -> TimeExceptionFeedback(TimeExceptionSound.RELEASE, 0f, 0f, 0, TimeExceptionHaptic.SOFT)
            else -> null
        }
    }
}

class TimeExceptionSoundPlayer(context: Context) {
    private val appContext = context.applicationContext
    private val audioManager = appContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
    private val soundPool: SoundPool = SoundPool.Builder()
        .setMaxStreams(1)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        .build()

    private val loadedIds = mutableMapOf<TimeExceptionSound, Int>()
    private var activeStreamId: Int = 0
    private var released = false

    init {
        TimeExceptionSound.entries.forEach { sound ->
            loadedIds[sound] = soundPool.load(appContext, sound.rawResId, 1)
        }
    }

    fun play(sound: TimeExceptionSound) {
        if (released) return
        if (audioManager?.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        val soundId = loadedIds[sound] ?: return
        if (activeStreamId != 0) {
            soundPool.stop(activeStreamId)
        }
        activeStreamId = soundPool.play(soundId, 1f, 1f, 1, 0, 1f)
    }

    fun release() {
        if (released) return
        released = true
        soundPool.release()
    }
}

object TimeExceptionHaptics {
    fun play(view: View, haptic: TimeExceptionHaptic) {
        val constant = when (haptic) {
            TimeExceptionHaptic.NONE -> return
            TimeExceptionHaptic.LIGHT -> HapticFeedbackConstants.CLOCK_TICK
            TimeExceptionHaptic.MEDIUM -> HapticFeedbackConstants.CONTEXT_CLICK
            TimeExceptionHaptic.SOFT -> HapticFeedbackConstants.KEYBOARD_TAP
        }
        view.performHapticFeedback(constant)
    }
}
