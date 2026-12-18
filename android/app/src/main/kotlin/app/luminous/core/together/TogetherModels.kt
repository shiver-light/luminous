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

enum class CaptureScope(val title: String) {
    PERSONAL("个人"),
    TOGETHER("彼此"),
}

enum class CaptureSchedule(val wireValue: String, val title: String) {
    SAME_DAY("sameDay", "同日"),
    ACROSS_DAYS("acrossDays", "跨日"),
}

enum class TogetherInspirationMode(val wireValue: String, val title: String) {
    CHOOSE_ONE_OF_THREE("chooseOneOfThree", "三选一"),
    RANDOM("random", "每日随机"),
    FREE("free", "无主题"),
}

enum class TogetherLifecycleState {
    AVAILABLE,
    CONFIGURED,
    PARTIAL,
    DEVELOPING,
    COMPLETED,
    EXPIRED,
    CANCELLED,
}

data class ResolvedPromptAssignment(
    val fullTitle: String,
    val englishTitle: String,
    val myPrompt: String,
    val partnerPrompt: String,
    val myColorHex: String?,
    val partnerColorHex: String?,
    val myFrameIndex: Int,
    val partnerFrameIndex: Int,
    val myExposureIndex: Int,
    val partnerExposureIndex: Int,
    val myScheduledDay: String,
    val emphasizedHalf: Int,
)

object PromptAssignmentResolver {
    fun resolve(
        candidate: app.luminous.core.session.TogetherPromptCandidate,
        schedule: CaptureSchedule,
        userAId: String,
        userBId: String,
        currentUserId: String?,
        roleTurn: String,
    ): ResolvedPromptAssignment {
        val firstIsA = roleTurn != "B"
        val amIFirst = when (currentUserId) {
            userAId -> firstIsA
            userBId -> !firstIsA
            else -> true
        }
        val myIdx = if (amIFirst) 0 else 1
        val partnerIdx = 1 - myIdx

        val isFree = candidate.promptType == "free"
        val hasDualPrompt = !candidate.firstPrompt.isNullOrBlank() && !candidate.secondPrompt.isNullOrBlank()
        val isColorPair = candidate.promptType == "colorPair" &&
            !candidate.colorHexA.isNullOrBlank() && !candidate.colorHexB.isNullOrBlank()

        val p0 = when {
            isColorPair -> candidate.colorNameA?.takeIf { it.isNotBlank() }
                ?: candidate.firstPrompt?.takeIf { it.isNotBlank() }
                ?: candidate.promptTitle
            hasDualPrompt -> candidate.firstPrompt!!
            isFree -> "无题"
            else -> candidate.promptTitle
        }
        val p1 = when {
            isColorPair -> candidate.colorNameB?.takeIf { it.isNotBlank() }
                ?: candidate.secondPrompt?.takeIf { it.isNotBlank() }
                ?: candidate.promptTitle
            hasDualPrompt -> candidate.secondPrompt!!
            isFree -> "无题"
            else -> candidate.promptTitle
        }

        val c0 = candidate.colorHexA
        val c1 = if (isColorPair) candidate.colorHexB else candidate.colorHexA

        val day0 = "TODAY"
        val day1 = if (schedule == CaptureSchedule.ACROSS_DAYS) "TOMORROW" else "TODAY"

        return ResolvedPromptAssignment(
            fullTitle = candidate.promptTitle,
            englishTitle = candidate.englishTitle.orEmpty(),
            myPrompt = if (amIFirst) p0 else p1,
            partnerPrompt = if (amIFirst) p1 else p0,
            myColorHex = if (amIFirst) c0 else c1,
            partnerColorHex = if (amIFirst) c1 else c0,
            myFrameIndex = myIdx,
            partnerFrameIndex = partnerIdx,
            myExposureIndex = myIdx,
            partnerExposureIndex = partnerIdx,
            myScheduledDay = if (amIFirst) day0 else day1,
            emphasizedHalf = myIdx,
        )
    }
}

enum class TogetherCaptureMode(
    val wireCaptureFormat: String,
    val title: String,
    val englishTitle: String,
) {
    SAME_PROMPT("single", "同题", "TOGETHER"),
    TWO_HALVES("halfFrame", "半格", "HALF FRAME"),
    DOUBLE_EXPOSURE("doubleExposure", "双曝", "DOUBLE EXPOSURE");

    val isComposedFormat: Boolean
        get() = this == TWO_HALVES || this == DOUBLE_EXPOSURE

    companion object {
        fun parse(raw: String?): TogetherCaptureMode? {
            val trimmed = raw?.trim()?.takeIf { it.isNotEmpty() } ?: return null
            return when (trimmed) {
                "single", "samePrompt" -> SAME_PROMPT
                "halfFrame" -> TWO_HALVES
                "doubleExposure" -> DOUBLE_EXPOSURE
                else -> {
                    runCatching { android.util.Log.w("TogetherCaptureMode", "Unknown wire captureFormat: $trimmed") }
                    null
                }
            }
        }

        fun resolve(confirmed: String?, fallback: String?): TogetherCaptureMode? {
            val trimmed = confirmed?.trim()?.takeIf { it.isNotEmpty() }
            return if (trimmed != null) parse(trimmed) else parse(fallback)
        }
    }
}

data class CapturePromptPresentation(
    val scope: String,
    val sessionId: String? = null,
    val dayKey: String,
    val promptId: String? = null,
    val promptType: String? = null,
    val fullTitle: String,
    val englishTitle: String? = null,
    val myPrompt: String,
    val partnerPrompt: String? = null,
    val myColorHex: String? = null,
    val partnerColorHex: String? = null,
    val assignmentIndex: Int = 0,
    val partnerAssignmentIndex: Int = 1,
    val frameIndex: Int = 0,
    val exposureIndex: Int = 0,
    val captureFormat: TogetherCaptureMode? = null,
    val captureSchedule: String = "sameDay",
    val scheduledDay: String? = null,
    val isDualPrompt: Boolean = false,
    val isColorPair: Boolean = false,
    val isConfirmed: Boolean = true,
    val isFreestyle: Boolean = false,
) {
    val cameraEyebrow: String
        get() = if (scope == "together") {
            when {
                isFreestyle -> "FREESTYLE / BETWEEN US"
                !isConfirmed -> "BETWEEN US"
                else -> {
                    val step = if (assignmentIndex == 1) "02/02" else "01/02"
                    when {
                        isColorPair -> "COLOR PAIR · $step"
                        captureFormat == TogetherCaptureMode.TWO_HALVES -> "HALF FRAME · $step"
                        captureFormat == TogetherCaptureMode.DOUBLE_EXPOSURE -> "DOUBLE EXPOSURE · $step"
                        isDualPrompt -> "BETWEEN US · $step"
                        else -> "BETWEEN US"
                    }
                }
            }
        } else {
            when {
                isFreestyle -> "FREESTYLE / 今日灵光"
                captureSchedule == "acrossDays" -> {
                    val step = if (assignmentIndex == 1) "02/02" else "01/02"
                    "ACROSS DAYS · $step"
                }
                else -> "${promptType?.uppercase() ?: "POETRY"} / 今日灵光"
            }
        }

    val cameraTitle: String
        get() = if (isFreestyle) "今日，无题。" else myPrompt
}

object CapturePromptResolver {
    fun resolve(
        togetherSession: app.luminous.core.session.TogetherSessionPayload?,
        isPaired: Boolean,
        isTogetherScope: Boolean,
        myUserId: String?,
        personalMode: app.luminous.models.InspirationMode?,
        personalPrompt: app.luminous.models.PhotoPrompt?,
        acrossTimeWork: app.luminous.core.acrosstime.AcrossTimeWork?,
        dayKey: String,
    ): CapturePromptPresentation {
        if (isPaired && isTogetherScope && togetherSession != null) {
            val mode = TogetherCaptureMode.resolve(
                togetherSession.confirmedCaptureFormat,
                togetherSession.captureFormat,
            )
            val isFreestyle = (togetherSession.selectionMode == "free") ||
                (togetherSession.myResolvedPrompt?.promptTitle == "无题")
            val isConfirmed = isFreestyle ||
                togetherSession.selectionLocked == true ||
                togetherSession.alreadyConfirmed ||
                togetherSession.myResolvedPrompt != null ||
                !togetherSession.myChoiceId.isNullOrBlank()

            val sortedAssignments = togetherSession.assignments.sortedBy { it.assignmentIndex }
            val myAssign = sortedAssignments.firstOrNull { it.userId == myUserId }
            val partnerAssign = sortedAssignments.firstOrNull { it.userId != myUserId }
                ?: sortedAssignments.firstOrNull { it.assignmentIndex != (myAssign?.assignmentIndex ?: 0) }

            val myIdx = myAssign?.assignmentIndex ?: if (togetherSession.userAId == myUserId) 0 else 1
            val partnerIdx = partnerAssign?.assignmentIndex ?: if (myIdx == 0) 1 else 0

            val resolvedFullTitle = togetherSession.myResolvedPrompt?.promptTitle
                ?: personalPrompt?.title
                ?: if (isFreestyle) "今日，无题。" else if (isConfirmed) "今日共同灵感" else "等待选择共同灵感"

            val myPromptText = when {
                isFreestyle -> "今日，无题。"
                !isConfirmed -> "等待选择共同灵感"
                !myAssign?.assignedPrompt.isNullOrBlank() -> myAssign!!.assignedPrompt!!
                !togetherSession.myResolvedPrompt?.hint.isNullOrBlank() && sortedAssignments.size >= 2 ->
                    togetherSession.myResolvedPrompt!!.hint!!
                else -> resolvedFullTitle
            }
            val partnerPromptText = partnerAssign?.assignedPrompt
            val myColor = myAssign?.assignedColorHex
            val partnerColor = partnerAssign?.assignedColorHex
            val isColorPair = (myColor != null && partnerColor != null) ||
                (personalPrompt?.type == "colorPair")
            val isDualPrompt = isColorPair ||
                (!partnerPromptText.isNullOrBlank() && myPromptText != partnerPromptText) ||
                (myPromptText != resolvedFullTitle && isConfirmed && !isFreestyle)

            return CapturePromptPresentation(
                scope = "together",
                sessionId = togetherSession.sessionId,
                dayKey = togetherSession.sessionDate,
                promptId = togetherSession.myResolvedPrompt?.promptId,
                promptType = personalPrompt?.type,
                fullTitle = resolvedFullTitle,
                myPrompt = myPromptText,
                partnerPrompt = partnerPromptText,
                myColorHex = myColor,
                partnerColorHex = partnerColor,
                assignmentIndex = myIdx,
                partnerAssignmentIndex = partnerIdx,
                frameIndex = myAssign?.frameIndex ?: myIdx,
                exposureIndex = myAssign?.exposureIndex ?: myIdx,
                captureFormat = mode,
                captureSchedule = togetherSession.captureSchedule,
                scheduledDay = myAssign?.scheduledDay,
                isDualPrompt = isDualPrompt,
                isColorPair = isColorPair,
                isConfirmed = isConfirmed,
                isFreestyle = isFreestyle,
            )
        }

        if (acrossTimeWork != null) {
            val isSecond = (acrossTimeWork.state == app.luminous.core.acrosstime.AcrossTimeWorkState.READY_FOR_SECOND)
            val snap = acrossTimeWork.pairedPromptSnapshot
            val stepPrompt = if (isSecond) (snap?.secondPrompt ?: snap?.title) else (snap?.firstPrompt ?: snap?.title)
            val full = snap?.title ?: personalPrompt?.title ?: "今日命题"
            return CapturePromptPresentation(
                scope = "personal",
                dayKey = dayKey,
                promptId = snap?.id ?: personalPrompt?.id,
                promptType = personalPrompt?.type,
                fullTitle = full,
                englishTitle = snap?.englishTitle ?: personalPrompt?.englishTitle,
                myPrompt = stepPrompt ?: full,
                myColorHex = personalPrompt?.visual?.colors?.firstOrNull(),
                assignmentIndex = if (isSecond) 1 else 0,
                partnerAssignmentIndex = if (isSecond) 0 else 1,
                frameIndex = if (isSecond) 1 else 0,
                exposureIndex = if (isSecond) 1 else 0,
                captureSchedule = "acrossDays",
                isDualPrompt = snap != null,
                isConfirmed = true,
            )
        }

        val isFreestyle = (personalMode == app.luminous.models.InspirationMode.FREESTYLE)
        val title = if (isFreestyle) "今日，无题。" else (personalPrompt?.title ?: "等待灵光")
        return CapturePromptPresentation(
            scope = "personal",
            dayKey = dayKey,
            promptId = personalPrompt?.id,
            promptType = personalPrompt?.type,
            fullTitle = title,
            englishTitle = personalPrompt?.englishTitle,
            myPrompt = title,
            myColorHex = personalPrompt?.visual?.colors?.firstOrNull(),
            isColorPair = personalPrompt?.type == "colorPair",
            isConfirmed = personalPrompt != null || isFreestyle,
            isFreestyle = isFreestyle,
        )
    }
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
data class CaptureContextSnapshot(
    val schemaVersion: Int = 1,
    val dayKey: String,
    val scope: String, // "personal" | "together"
    val promptId: String,
    val promptTitle: String,
    val englishTitle: String? = null,
    val promptType: String,
    val catalogVersion: String,
    val visualSeed: Long = 0L,
    val firstPrompt: String? = null,
    val secondPrompt: String? = null,
    val colorHexA: String? = null,
    val colorHexB: String? = null,
    val captureFormat: String,
    val captureSchedule: String,
    val inspirationMode: String,
    val pairingId: String? = null,
    val sessionId: String? = null,
    val assignmentIndex: Int? = null,
    val assignedPrompt: String? = null,
    val assignedColor: String? = null,
    val frameIndex: Int? = null,
    val exposureIndex: Int? = null,
    val capturedAtEpochMillis: Long,
    val personalRevealAtEpochMillis: Long,
)

@Serializable
data class PhotoSyncTask(
    val taskId: String,
    val sessionId: String,
    val pairingId: String? = null,
    val uploaderUserId: String? = null,
    val assignmentIndex: Int? = null,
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
    val renderMeta: String? = null,
)
