import Foundation

/// Composes a Two Halves (双人半格) artwork using HalfFrameRenderer with fixed server participant order
/// (Participant A = Left half, Participant B = Right half), never reordering by logged-in user.
enum TwoHalvesRenderer {
    static func render(
        participantAData: Data,
        participantBData: Data?,
        participantALabel: String,
        participantBLabel: String?,
        isFullResolution: Bool
    ) throws -> Data {
        try HalfFrameRenderer.render(
            firstData: participantAData,
            secondData: participantBData,
            profile: nil,
            firstSeed: 0,
            secondSeed: 0,
            firstDateLabel: participantALabel,
            secondDateLabel: participantBLabel,
            isFullResolution: isFullResolution
        )
    }

    static func canResetDayInTimeException(
        dayKey: String,
        session: SharedSessionPayload?,
        currentUserId: String?
    ) -> Bool {
        guard let session, session.sessionDate == dayKey else { return true }
        let isInitiator = session.initiatorUserId == currentUserId
        let myShot = isInitiator ? session.userAShotAt : session.userBShotAt
        // Once submitted to a shared session, the Time Exception egg cannot delete or revoke shared works.
        return myShot == nil
    }
}
