package app.luminous.core.session

import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiEndpoint
import app.luminous.core.network.ApiEnvelope
import app.luminous.core.network.ApiException
import app.luminous.core.network.HttpMethod
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.util.TimeZone

@Serializable
data class SharedSessionPayload(
    val sessionId: String,
    val pairingId: String,
    val sessionDate: String,
    val initiatorUserId: String,
    val initiatorTimezone: String,
    val partnerTimezone: String? = null,
    val sharedSeed: Long,
    val promptId: String,
    val promptTitle: String,
    val promptType: String,
    val captureFormat: String,
    val status: String,
    val userAShotAt: String? = null,
    val userBShotAt: String? = null,
    val expiresAt: String,
    val completedAt: String? = null,
)

@Serializable
data class TogetherPromptCandidate(
    val promptId: String,
    val promptTitle: String,
    val englishTitle: String? = null,
    val promptType: String,
    val hint: String? = null,
    val visualSeed: Long,
    val catalogVersion: String,
    val fromLabel: String? = null,
    val colorHexA: String? = null,
    val colorHexB: String? = null,
    val colorNameA: String? = null,
    val colorNameB: String? = null,
    val firstPrompt: String? = null,
    val secondPrompt: String? = null,
    val isSpecial: Boolean? = null,
)

@Serializable
data class ParticipantAssignmentPayload(
    val userId: String,
    val assignmentIndex: Int,
    val frameIndex: Int,
    val exposureIndex: Int,
    val assignedPrompt: String? = null,
    val assignedColorHex: String? = null,
    val scheduledDay: String? = null,
)

@Serializable
data class TogetherPreferencesPayload(
    val inspirationMode: String,
    val captureFormat: String? = null,
    val pendingInspirationMode: String? = null,
    val pendingCaptureFormat: String? = null,
    val pendingEffectiveDate: String? = null,
    val roleTurn: String,
    val nextRoleTurn: String? = null,
)

@Serializable
data class TogetherCadencePayload(
    val cadenceMode: String,
    val cadenceWeekday: Int? = null,
    val pendingCadenceMode: String? = null,
    val pendingCadenceWeekday: Int? = null,
    val pendingByUserId: String? = null,
    val deciderTurn: String,
)

@Serializable
data class TogetherParticipantServerStatus(
    val shutterConsumed: Boolean = false,
    val photoUploaded: Boolean = false,
    val captureFailed: Boolean = false,
)

@Serializable
data class TogetherRevealServerStatus(
    val ready: Boolean = false,
    val finalRevealAt: String? = null,
)

@Serializable
data class TogetherSessionPayload(
    val sessionId: String,
    val pairingId: String,
    val sessionDate: String,
    val initiatorUserId: String,
    val userAId: String,
    val userBId: String,
    val captureFormat: String,
    val confirmedCaptureFormat: String? = null,
    val promptLocked: Boolean = false,
    val captureFormatLocked: Boolean = false,
    val selectionLocked: Boolean = false,
    val captureSchedule: String = "sameDay",
    val selectionMode: String,
    val scheduleKind: String,
    val status: String,
    val lifecycleState: String = "available",
    val revision: Long,
    val startsAt: String,
    val expiresAt: String,
    val sharedSeed: Long,
    val myCandidates: List<TogetherPromptCandidate> = emptyList(),
    val myChoiceId: String? = null,
    val selectedByUserId: String? = null,
    val alreadyConfirmed: Boolean = false,
    val assignments: List<ParticipantAssignmentPayload> = emptyList(),
    val roleTurn: String = "A",
    val partnerHasChosen: Boolean = false,
    val partnerEligible: Boolean? = null,
    val eligibilitySummary: String = "waiting_confirmation",
    val selectionLockedAt: String? = null,
    val myResolvedPrompt: TogetherPromptCandidate? = null,
    val conflictResolvedBy: String? = null,
    val deciderTurn: String = "A",
    val userAShotAt: String? = null,
    val userBShotAt: String? = null,
    val completedAt: String? = null,
    val myStatus: TogetherParticipantServerStatus? = null,
    val partnerStatus: TogetherParticipantServerStatus? = null,
    val revealStatus: TogetherRevealServerStatus? = null,
)

@Serializable
private data class CreateSessionBody(
    val sessionDate: String,
    val timezone: String,
    val promptId: String,
    val promptTitle: String,
    val promptType: String,
    val captureFormat: String,
    val sharedSeed: Long? = null,
)

@Serializable
private data class JoinSessionBody(val timezone: String)

@Serializable
private data class RecordShotBody(val localDate: String)

@Serializable
private data class UpdatePreferencesBody(val inspirationMode: String)

@Serializable
private data class ConfirmFirstWinsBody(
    val choiceId: String? = null,
    val captureFormat: String,
    val format: String,
    val schedule: String,
    val expectedRevision: Long? = null,
    val idempotencyKey: String? = null,
)

@Serializable
private data class ShootTogetherBody(
    val captureFormat: String? = null,
    val operationId: String? = null,
    val captureFailed: Boolean = false,
)

@Serializable
private data class ResetTogetherShutterBody(
    val operationId: String? = null,
    val expectedRevision: Long? = null,
)

@Serializable
private data class UpdateCadenceBody(
    val cadenceMode: String,
    val cadenceWeekday: Int? = null,
    val confirm: Boolean = false,
)

@Serializable
private data class CreateTogetherBody(
    val sessionDate: String,
    val timezone: String,
    val captureFormat: String,
    val selectionMode: String,
    val scheduleKind: String,
    val eligible: Boolean? = null,
)

@Serializable
private data class EligibilityBody(val eligible: Boolean)

@Serializable
private data class SelectionBody(val choiceId: String, val expectedRevision: Long? = null)

class SharedSessionService(
    private val client: ApiClient,
    private val identity: DeviceIdentityStore,
    private val json: Json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    },
) {
    suspend fun fetchCurrent(date: String? = null): SharedSessionPayload? {
        val token = requireAccessToken()
        val path = if (date.isNullOrBlank()) {
            "/api/v1/sessions/current"
        } else {
            "/api/v1/sessions/current?date=$date"
        }
        return client.send<ApiEnvelope<SharedSessionPayload?>>(
            ApiEndpoint(path = path, method = HttpMethod.GET, bearerToken = token),
        ).value.data
    }

    suspend fun createSession(
        sessionDate: String,
        timezone: String = TimeZone.getDefault().id,
        promptId: String,
        promptTitle: String,
        promptType: String,
        captureFormat: String = "single",
        sharedSeed: Long? = null,
    ): SharedSessionPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(
            CreateSessionBody(sessionDate, timezone, promptId, promptTitle, promptType, captureFormat, sharedSeed),
        )
        return client.send<ApiEnvelope<SharedSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun joinSession(sessionId: String, timezone: String = TimeZone.getDefault().id): SharedSessionPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(JoinSessionBody(timezone = timezone))
        return client.send<ApiEnvelope<SharedSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions/$sessionId/join", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun recordShot(sessionId: String, localDate: String): SharedSessionPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(RecordShotBody(localDate = localDate))
        return client.send<ApiEnvelope<SharedSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions/$sessionId/shoot", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    // Phase 9: Together Selection, Eligibility & Cadence
    suspend fun getCadence(): TogetherCadencePayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<TogetherCadencePayload>>(
            ApiEndpoint(path = "/api/v1/together/cadence", method = HttpMethod.GET, bearerToken = token),
        ).value.data
    }

    suspend fun updateCadence(cadenceMode: String, weekday: Int? = null, confirm: Boolean = false): TogetherCadencePayload {
        val token = requireAccessToken()
        val body = json.encodeToString(UpdateCadenceBody(cadenceMode, weekday, confirm))
        return client.send<ApiEnvelope<TogetherCadencePayload>>(
            ApiEndpoint(path = "/api/v1/together/cadence", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun getPreferences(): TogetherPreferencesPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<TogetherPreferencesPayload>>(
            ApiEndpoint(path = "/api/v1/together/preferences", method = HttpMethod.GET, bearerToken = token),
        ).value.data
    }

    suspend fun updatePreferences(inspirationMode: String): TogetherPreferencesPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(UpdatePreferencesBody(inspirationMode))
        return client.send<ApiEnvelope<TogetherPreferencesPayload>>(
            ApiEndpoint(path = "/api/v1/together/preferences", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun getOrCreateDayContext(
        date: String? = null,
        timezone: String = TimeZone.getDefault().id,
        format: String = "halfFrame",
        schedule: String = "sameDay",
    ): TogetherSessionPayload {
        val token = requireAccessToken()
        val datePart = if (date.isNullOrBlank()) "" else "&date=$date"
        val path = "/api/v1/sessions/together/context?timezone=$timezone&format=$format&schedule=$schedule$datePart"
        return client.send<ApiEnvelope<TogetherSessionPayload>>(
            ApiEndpoint(path = path, method = HttpMethod.GET, bearerToken = token),
        ).value.data
    }

    suspend fun confirmFirstWins(
        sessionId: String,
        choiceId: String?,
        format: String,
        schedule: String = "sameDay",
        expectedRevision: Long? = null,
        idempotencyKey: String? = null,
    ): TogetherSessionPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(
            ConfirmFirstWinsBody(choiceId, format, format, schedule, expectedRevision, idempotencyKey),
        )
        return client.send<ApiEnvelope<TogetherSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions/$sessionId/confirm", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun fetchCurrentTogether(date: String? = null): TogetherSessionPayload? {
        val token = requireAccessToken()
        val path = if (date.isNullOrBlank()) {
            "/api/v1/sessions/together/current"
        } else {
            "/api/v1/sessions/together/current?date=$date"
        }
        return client.send<ApiEnvelope<TogetherSessionPayload?>>(
            ApiEndpoint(path = path, method = HttpMethod.GET, bearerToken = token),
        ).value.data
    }

    suspend fun createTogetherSession(
        sessionDate: String,
        timezone: String = TimeZone.getDefault().id,
        captureFormat: String = "halfFrame",
        selectionMode: String = "threeChoice",
        scheduleKind: String = "today",
        eligible: Boolean? = null,
    ): TogetherSessionPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(
            CreateTogetherBody(sessionDate, timezone, captureFormat, selectionMode, scheduleKind, eligible),
        )
        return client.send<ApiEnvelope<TogetherSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions/together", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun reportEligibility(sessionId: String, eligible: Boolean): TogetherSessionPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(EligibilityBody(eligible))
        return client.send<ApiEnvelope<TogetherSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions/$sessionId/eligibility", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun submitSelection(sessionId: String, choiceId: String, expectedRevision: Long? = null): TogetherSessionPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(SelectionBody(choiceId, expectedRevision))
        return client.send<ApiEnvelope<TogetherSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions/$sessionId/selection", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun cancelTogetherSession(sessionId: String): TogetherSessionPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<TogetherSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions/$sessionId/cancel", method = HttpMethod.POST, bearerToken = token),
        ).value.data
    }

    suspend fun withdrawTogetherSession(sessionId: String): TogetherSessionPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<TogetherSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions/$sessionId/withdraw", method = HttpMethod.POST, bearerToken = token),
        ).value.data
    }

    suspend fun shootTogether(
        sessionId: String,
        captureFormat: String? = null,
        operationId: String? = null,
        captureFailed: Boolean = false,
    ): TogetherSessionPayload {
        val token = requireAccessToken()
        val body = if (captureFormat != null || operationId != null || captureFailed) {
            json.encodeToString(ShootTogetherBody(captureFormat, operationId, captureFailed))
        } else {
            null
        }
        return client.send<ApiEnvelope<TogetherSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions/$sessionId/together-shoot", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun resetTogetherShutter(
        sessionId: String,
        operationId: String? = null,
        expectedRevision: Long? = null,
    ): TogetherSessionPayload {
        val token = requireAccessToken()
        val body = if (operationId != null || (expectedRevision != null && expectedRevision > 0L)) {
            json.encodeToString(ResetTogetherShutterBody(operationId, expectedRevision))
        } else {
            null
        }
        return client.send<ApiEnvelope<TogetherSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions/$sessionId/together-reset-shutter", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun resetTogetherPrompt(sessionId: String): TogetherSessionPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<TogetherSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions/$sessionId/together-reset-prompt", method = HttpMethod.POST, bearerToken = token),
        ).value.data
    }

    private fun requireAccessToken(): String =
        identity.loadSession()?.accessToken?.takeIf { it.isNotBlank() }
            ?: throw ApiException.HttpStatus(401, 10401, "not_authenticated", null)
}
