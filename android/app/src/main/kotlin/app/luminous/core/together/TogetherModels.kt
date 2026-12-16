package app.luminous.core.together

import kotlinx.serialization.Serializable

enum class BetweenUsRelationshipState {
    UNREGISTERED,
    UNPAIRED,
    CREATING_INVITATION,
    INVITATION_PENDING,
    AWAITING_CONFIRMATION,
    PAIRED,
    UNPAIRING,
    DISCONNECTED,
    RECOVERABLE_ERROR,
}

enum class TogetherCaptureMode(
    val wireCaptureFormat: String,
    val title: String,
    val englishTitle: String,
) {
    SAME_PROMPT("single", "共同命题", "SAME PROMPT"),
    TWO_HALVES("halfFrame", "双人半格", "TWO HALVES"),
}

enum class TogetherSessionUiState {
    IDLE,
    AWAITING_PARTNER,
    ACTIVE,
    CAPTURED_LOCALLY,
    UPLOADING,
    WAITING_FOR_PARTNER,
    DEVELOPING,
    READY_TO_REVEAL,
    COMPLETED,
    SYNC_FAILED,
    CANCELLED,
}

enum class TimelineScope {
    PERSONAL,
    TOGETHER,
}

enum class TimelineDisplayMode {
    PHOTO,
    CHROMA,
}

@Serializable
data class TogetherPrivacySettings(
    val sharedReminderEnabled: Boolean = false,
    val shareCity: Boolean = false,
    val shareWeather: Boolean = false,
    val shareTemperature: Boolean = false,
    val shareDirection: Boolean = false,
    val shareOrientation: Boolean = false,
    val shareDeviceModel: Boolean = false,
)

@Serializable
enum class PhotoSyncTaskState {
    PENDING,
    PREPARING,
    UPLOADING,
    VERIFYING,
    COMPLETED,
    RETRY_SCHEDULED,
    FAILED,
    CANCELLED,
}

@Serializable
data class PhotoSyncTask(
    val taskId: String,
    val sessionId: String,
    val localCaptureId: String,
    val remotePhotoId: String? = null,
    val localFilePath: String,
    val remoteStorageKey: String? = null,
    val state: PhotoSyncTaskState,
    val retryCount: Int,
    val nextRetryAtMillis: Long? = null,
    val lastError: String? = null,
    val createdAtMillis: Long,
    val updatedAtMillis: Long,
    val contentSha256: String,
    val idempotencyKey: String,
    val halfFrameSlot: String? = null,
    val revealDelaySeconds: Int? = null,
)
