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

enum class TogetherSelectionMode(
    val wireValue: String,
    val title: String,
    val ruleDescription: String,
) {
    THREE_CHOICE(
        "threeChoice",
        "共同三选一",
        "双方看到相同的三个候选。同选即同题；双人半格异选各拍自己；严格共同命题分歧时由当轮决定者（首次 A，完成后轮换）决定。",
    ),
    RANDOM("random", "共同随机", "由服务端一次性固化共同题目快照，双方接受后直接锁定。"),
    FREE("free", "自由拍摄", "无固定命题，各自记录当下，双方接受后直接锁定。"),
    PICK_FOR_PARTNER(
        "pickForPartner",
        "为你选题",
        "仅双人半格开放：各自从三个固定候选中为对方选一题，双方提交后互换。",
    ),
}

enum class TogetherCadenceMode(val wireValue: String, val title: String) {
    OCCASIONAL("occasional", "偶尔一起"),
    DAILY("daily", "每天"),
    WEEKLY("weekly", "每周指定一天"),
    WEEKEND("weekend", "周末"),
}

enum class TogetherEligibilityBanner(val label: String) {
    START_TODAY("开始今日摄影"),
    START_TOMORROW("明天开始"),
    WAITING_CONFIRMATION("等待确认"),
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
