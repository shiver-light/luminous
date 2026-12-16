package app.luminous.core.together

import app.luminous.core.acrosstime.HalfFrameRenderer
import app.luminous.core.session.SharedSessionPayload

/**
 * Composes a Two Halves (双人半格) artwork using HalfFrameRenderer with fixed server participant order
 * (Participant A = Left half, Participant B = Right half), never reordering by logged-in user.
 */
object TwoHalvesRenderer {
    suspend fun renderJpeg(
        participantABytes: ByteArray,
        participantBBytes: ByteArray?,
        participantALabel: String,
        participantBLabel: String?,
        isFullResolution: Boolean,
    ): ByteArray? = HalfFrameRenderer.renderJpeg(
        firstBytes = participantABytes,
        secondBytes = participantBBytes,
        profile = null,
        firstSeed = 0L,
        secondSeed = 0L,
        firstDateLabel = participantALabel,
        secondDateLabel = participantBLabel,
        isFullResolution = isFullResolution,
    )

    fun canResetDayInTimeException(
        dayKey: String,
        session: SharedSessionPayload?,
        currentUserId: String?,
    ): Boolean {
        if (session == null || session.sessionDate != dayKey) return true
        val isInitiator = session.initiatorUserId == currentUserId
        val myShot = if (isInitiator) session.userAShotAt else session.userBShotAt
        // Once submitted to a shared session, the Time Exception egg cannot delete or revoke shared works.
        return myShot == null
    }
}
