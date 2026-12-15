package app.luminous.core.acrosstime

import app.luminous.core.chroma.ChromaSignature
import app.luminous.core.seasonal.DevelopmentSnapshot
import kotlinx.serialization.Serializable

@Serializable
enum class CaptureFormat(
    val id: String,
    val chineseName: String,
    val englishName: String,
    val shortDescriptionZh: String,
) {
    SINGLE("single", "单幅", "SINGLE", "一天，一个瞬间。"),
    HALF_FRAME("halfFrame", "半格", "HALF FRAME", "两个瞬间，彼此相邻。"),
    DOUBLE_EXPOSURE("doubleExposure", "双曝", "DOUBLE EXPOSURE", "让昨天的光，落在今天。");

    val isAcrossTime: Boolean
        get() = this != SINGLE

    companion object {
        fun fromId(raw: String?): CaptureFormat =
            entries.firstOrNull { it.id == raw } ?: SINGLE
    }
}

@Serializable
enum class AcrossTimeIntervalType(val id: String) {
    NEXT_DAY("nextDay"),
    SEVEN_DAYS("sevenDays"),
    ONE_MONTH("oneMonth"),
    ONE_YEAR("oneYear"),
    CUSTOM_DATE("customDate");

    companion object {
        fun fromId(raw: String?): AcrossTimeIntervalType =
            entries.firstOrNull { it.id == raw } ?: NEXT_DAY
    }
}

@Serializable
enum class AcrossTimeWorkState(val id: String) {
    DRAFT("draft"),
    CAPTURING_FIRST("capturingFirst"),
    WAITING_FOR_SECOND("waitingForSecond"),
    READY_FOR_SECOND("readyForSecond"),
    CAPTURING_SECOND("capturingSecond"),
    COMPOSITING("compositing"),
    COMPLETED("completed"),
    FINALIZED_AS_SINGLE("finalizedAsSingle"),
    RECOVERABLE_ERROR("recoverableError");

    val isPendingContinuation: Boolean
        get() = when (this) {
            WAITING_FOR_SECOND, READY_FOR_SECOND, CAPTURING_SECOND, COMPOSITING, RECOVERABLE_ERROR -> true
            DRAFT, CAPTURING_FIRST, COMPLETED, FINALIZED_AS_SINGLE -> false
        }

    companion object {
        fun fromId(raw: String?): AcrossTimeWorkState =
            entries.firstOrNull { it.id == raw } ?: DRAFT
    }
}

@Serializable
enum class DoubleExposureBlendMode(val id: String) {
    SCREEN("screen"),
    LIGHTEN("lighten"),
    EXPOSURE_BLEND("exposureBlend");

    companion object {
        fun fromId(raw: String?): DoubleExposureBlendMode =
            entries.firstOrNull { it.id == raw } ?: SCREEN
    }
}

enum class DoubleExposurePreviewMode(val label: String) {
    GHOST("GHOST"),
    LIVE("LIVE"),
    CLEAR("CLEAR");

    fun next(): DoubleExposurePreviewMode = when (this) {
        GHOST -> LIVE
        LIVE -> CLEAR
        CLEAR -> GHOST
    }
}

@Serializable
data class PairedPrompt(
    val id: String,
    val format: String,
    val title: String,
    val englishTitle: String,
    val firstPrompt: String,
    val secondPrompt: String,
    val visualType: String,
    val visualVariant: String,
    val visualSeed: Int,
    val colors: List<String>? = null,
    val compositionTip: String? = null,
    val contentVersion: Int = 1,
) {
    val captureFormat: CaptureFormat
        get() = CaptureFormat.fromId(format)
}

@Serializable
data class CaptureRecordSnapshot(
    val captureID: String,
    val workID: String,
    val frameIndex: Int,
    val capturedAtEpochMillis: Long,
    val effectiveDayID: String,
    val timeZoneIdentifier: String,
    val sourceImageName: String,
    val thumbnailName: String,
    val revealAtEpochMillis: Long,
    val momentJson: String? = null,
    val developmentSnapshot: DevelopmentSnapshot? = null,
    val filmProfileID: String? = null,
    val paperProfileID: String? = null,
    val filmSeed: Long? = null,
    val chromaSignature: ChromaSignature? = null,
)

@Serializable
data class AcrossTimeWork(
    val workID: String,
    val format: CaptureFormat,
    val state: AcrossTimeWorkState,
    val createdAtEpochMillis: Long,
    val updatedAtEpochMillis: Long,
    val firstCapture: CaptureRecordSnapshot? = null,
    val secondCapture: CaptureRecordSnapshot? = null,
    val firstCaptureDate: String,
    val secondCaptureDate: String? = null,
    val earliestSecondCaptureDate: String,
    val intervalType: AcrossTimeIntervalType = AcrossTimeIntervalType.NEXT_DAY,
    val pairedPromptSnapshot: PairedPrompt? = null,
    val inspirationModeRaw: String,
    val filmProfileID: String? = null,
    val paperProfileID: String? = null,
    val filmSeed: Long? = null,
    val blendMode: DoubleExposureBlendMode = DoubleExposureBlendMode.SCREEN,
    val finalDevelopmentSnapshot: DevelopmentSnapshot? = null,
    val finalImageName: String? = null,
    val finalThumbnailName: String? = null,
    val finalRevealAtEpochMillis: Long? = null,
    val finalChromaSignature: ChromaSignature? = null,
    val recoveryStage: String? = null,
    val schemaVersion: Int = 1,
) {
    val activeFrameIndex: Int
        get() = if (firstCapture == null) 1 else 2

    fun effectiveState(todayKey: String): AcrossTimeWorkState = when (state) {
        AcrossTimeWorkState.WAITING_FOR_SECOND, AcrossTimeWorkState.READY_FOR_SECOND -> {
            if (todayKey >= earliestSecondCaptureDate && todayKey > firstCaptureDate) {
                AcrossTimeWorkState.READY_FOR_SECOND
            } else {
                AcrossTimeWorkState.WAITING_FOR_SECOND
            }
        }
        else -> state
    }
}
