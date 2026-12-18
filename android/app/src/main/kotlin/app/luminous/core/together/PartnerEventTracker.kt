package app.luminous.core.together

import android.content.SharedPreferences
import app.luminous.core.session.TogetherSessionPayload
import java.util.UUID

sealed interface PartnerEventType {
    data object PairingEstablished : PartnerEventType
    data object PairingDissolved : PartnerEventType
    data class PromptSelected(val title: String?) : PartnerEventType
    data object PromptReset : PartnerEventType
    data object PartnerCaptured : PartnerEventType
    data object PartnerShutterReset : PartnerEventType
    data class ArtworkReady(val mode: TogetherCaptureMode) : PartnerEventType

    fun message(): String = when (this) {
        PairingEstablished -> "你们开始共同记录时间了。"
        PairingDissolved -> "共同摄影已结束。"
        is PromptSelected -> if (!title.isNullOrBlank()) "对方选择了「$title」。" else "今天的共同灵感已确定。"
        PromptReset -> "今天的灵感可以重新选择了。"
        PartnerCaptured -> "对方完成了今天的拍摄。"
        PartnerShutterReset -> "对方重新获得了今天的快门。"
        is ArtworkReady -> when (mode) {
            TogetherCaptureMode.TWO_HALVES -> "你们的半格照片已显影。"
            TogetherCaptureMode.DOUBLE_EXPOSURE -> "两束光，终于重叠。"
            TogetherCaptureMode.SAME_PROMPT -> "今天的两张照片，相遇了。"
        }
    }
}

data class PartnerEvent(
    val type: PartnerEventType,
    val dedupeKey: String,
    val message: String = type.message(),
    val id: String = "$dedupeKey#${UUID.randomUUID().toString().take(8)}",
)

class PartnerEventTracker(
    private val prefs: SharedPreferences? = null,
    private val storageKey: String = "luminous_partner_seen_events_v1",
) {
    private val seenKeysOrder = mutableListOf<String>()
    private val seenKeysSet = mutableSetOf<String>()
    private val maxSeenKeys = 160

    init {
        val raw = prefs?.getString(storageKey, null)
        if (!raw.isNullOrBlank()) {
            raw.split("|").filter { it.isNotBlank() }.forEach { key ->
                if (seenKeysSet.add(key)) {
                    seenKeysOrder.add(key)
                }
            }
        }
    }

    fun markHandled(dedupeKey: String) {
        if (!seenKeysSet.add(dedupeKey)) return
        seenKeysOrder.add(dedupeKey)
        if (seenKeysOrder.size > maxSeenKeys) {
            val overflow = seenKeysOrder.size - maxSeenKeys
            repeat(overflow) {
                val removed = seenKeysOrder.removeAt(0)
                seenKeysSet.remove(removed)
            }
        }
        prefs?.edit()?.putString(storageKey, seenKeysOrder.joinToString("|"))?.apply()
    }

    fun markLocalPromptReset(sessionId: String, revision: Long) {
        markHandled("promptReset:$sessionId:$revision")
    }

    fun markLocalPromptConfirm(sessionId: String, revision: Long) {
        markHandled("promptSelected:$sessionId:$revision")
    }

    fun markLocalPairingEstablished(pairingId: String) {
        markHandled("pairingEstablished:$pairingId")
    }

    fun markLocalPairingDissolved(pairingId: String) {
        markHandled("pairingDissolved:$pairingId")
    }

    fun evaluatePairingTransition(
        previousState: BetweenUsRelationshipState,
        nextState: BetweenUsRelationshipState,
        pairingId: String?,
        isInitialHydration: Boolean,
    ): PartnerEvent? {
        if (isInitialHydration || pairingId.isNullOrBlank()) return null
        if (previousState == BetweenUsRelationshipState.INVITATION_PENDING &&
            nextState == BetweenUsRelationshipState.PAIRED
        ) {
            return emitIfNew(PartnerEventType.PairingEstablished, "pairingEstablished:$pairingId")
        }
        if (previousState == BetweenUsRelationshipState.PAIRED &&
            nextState == BetweenUsRelationshipState.UNPAIRED
        ) {
            return emitIfNew(PartnerEventType.PairingDissolved, "pairingDissolved:$pairingId")
        }
        return null
    }

    fun evaluateSessionTransition(
        previous: TogetherSessionPayload?,
        incoming: TogetherSessionPayload,
        myUserId: String,
        persistedPartnerShot: Boolean,
        isInitialHydration: Boolean,
    ): List<PartnerEvent> {
        if (isInitialHydration) return emptyList()
        val events = mutableListOf<PartnerEvent>()
        val prev = if (previous?.sessionId == incoming.sessionId) previous else null

        val isA = incoming.userAId == myUserId
        val partnerShotBefore = if (isA) prev?.userBShotAt != null else prev?.userAShotAt != null
        val partnerShotNow = if (isA) incoming.userBShotAt != null else incoming.userAShotAt != null
        val hadPartnerShot = partnerShotBefore || persistedPartnerShot

        val lockedBefore = prev?.captureFormatLocked == true || prev?.selectionLockedAt != null
        val lockedNow = incoming.captureFormatLocked || incoming.selectionLockedAt != null

        if (lockedBefore && !lockedNow) {
            emitIfNew(
                PartnerEventType.PromptReset,
                "promptReset:${incoming.sessionId}:${incoming.revision}",
            )?.let { events.add(it) }
        } else if (lockedNow &&
            !incoming.selectedByUserId.isNullOrBlank() &&
            incoming.selectedByUserId != myUserId
        ) {
            val selectionChanged = !lockedBefore ||
                prev?.selectionLockedAt != incoming.selectionLockedAt ||
                prev?.selectedByUserId != incoming.selectedByUserId ||
                prev?.myResolvedPrompt?.promptId != incoming.myResolvedPrompt?.promptId
            if (selectionChanged) {
                emitIfNew(
                    PartnerEventType.PromptSelected(incoming.myResolvedPrompt?.promptTitle),
                    "promptSelected:${incoming.sessionId}:${incoming.revision}",
                )?.let { events.add(it) }
            }
        }

        if (partnerShotNow && !partnerShotBefore) {
            emitIfNew(
                PartnerEventType.PartnerCaptured,
                "partnerCaptured:${incoming.sessionId}:${incoming.revision}",
            )?.let { events.add(it) }
        } else if (!partnerShotNow && hadPartnerShot) {
            emitIfNew(
                PartnerEventType.PartnerShutterReset,
                "partnerShutterReset:${incoming.sessionId}:${incoming.revision}",
            )?.let { events.add(it) }
        }

        return events
    }

    fun evaluateArtworkReady(
        sessionId: String,
        dayKey: String,
        mode: TogetherCaptureMode,
        isInitialHydration: Boolean,
    ): PartnerEvent? {
        if (isInitialHydration) return null
        return emitIfNew(
            PartnerEventType.ArtworkReady(mode),
            "artworkReady:$sessionId:$dayKey",
        )
    }

    private fun emitIfNew(type: PartnerEventType, dedupeKey: String): PartnerEvent? {
        if (seenKeysSet.contains(dedupeKey)) return null
        markHandled(dedupeKey)
        return PartnerEvent(type = type, dedupeKey = dedupeKey)
    }
}
