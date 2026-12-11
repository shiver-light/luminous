package app.luminous

import app.luminous.core.shutter.CameraCapturing
import app.luminous.core.shutter.ShutterException
import app.luminous.core.shutter.ShutterGate
import app.luminous.core.shutter.ShutterSnapshot
import app.luminous.core.shutter.ShutterState
import app.luminous.core.shutter.ShutterStore
import app.luminous.core.time.Clock
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneOffset

private class InMemoryShutterStore(
    initial: List<ShutterSnapshot> = emptyList(),
) : ShutterStore {
    private val map = initial.associateBy { it.dayKey }.toMutableMap()

    override suspend fun getByDayKey(dayKey: String): ShutterSnapshot? = map[dayKey]

    override suspend fun getAll(): List<ShutterSnapshot> = map.values.toList()

    override suspend fun insertAtomic(snapshot: ShutterSnapshot) {
        if (map.containsKey(snapshot.dayKey)) throw IllegalStateException("Duplicate dayKey")
        map[snapshot.dayKey] = snapshot
    }

    override suspend fun updateState(dayKey: String, state: ShutterState, lastError: String?) {
        val current = map[dayKey] ?: return
        map[dayKey] = current.copy(state = state, lastError = lastError)
    }
}

private class FixedClock(var instant: Instant) : Clock {
    override fun now(): Instant = instant
}

class ShutterGateTest {
    private val dec11 = Instant.parse("2026-12-11T10:00:00Z")

    @Test
    fun singleClaimPerDayRejectsSecondClaim() = runTest {
        val store = InMemoryShutterStore()
        val gate = ShutterGate(store = store, clock = FixedClock(dec11), zoneProvider = { ZoneOffset.UTC })

        val first = gate.claim("token-1")
        assertTrue(first.isNew)
        assertEquals(ShutterState.CAPTURING, first.record.state)

        var rejected = false
        try {
            gate.claim("token-2")
        } catch (_: ShutterException.AlreadyUsed) {
            rejected = true
        }
        assertTrue("Second claim on same day must be rejected", rejected)
    }

    @Test
    fun tenConcurrentClaimsYieldExactlyOneWinner() = runTest {
        val store = InMemoryShutterStore()
        val gate = ShutterGate(store = store, clock = FixedClock(dec11), zoneProvider = { ZoneOffset.UTC })

        val results = (1..10).map { i ->
            async {
                runCatching { gate.claim("concurrent-$i") }
            }
        }.awaitAll()

        assertEquals(1, results.count { it.isSuccess })
        assertEquals(9, results.count { it.exceptionOrNull() is ShutterException.AlreadyUsed })
    }

    @Test
    fun preflightFailurePreservesEligibilityAndPostClaimFailureConsumes() = runTest {
        val store = InMemoryShutterStore()
        val gate = ShutterGate(store = store, clock = FixedClock(dec11), zoneProvider = { ZoneOffset.UTC })

        val notReadyCamera = object : CameraCapturing {
            override suspend fun preflight() {
                throw IllegalStateException("camera not ready")
            }
            override suspend fun capture(): ByteArray = byteArrayOf(1, 2, 3)
        }

        var unavailableThrown = false
        try {
            gate.capture(notReadyCamera, token = "t1")
        } catch (_: ShutterException.CameraUnavailable) {
            unavailableThrown = true
        }
        assertTrue(unavailableThrown)
        assertEquals(null, gate.record("2026-12-11"))

        val failingCaptureCamera = object : CameraCapturing {
            override suspend fun preflight() = Unit
            override suspend fun capture(): ByteArray {
                throw IllegalStateException("sensor failure")
            }
        }

        var captureFailedThrown = false
        try {
            gate.capture(failingCaptureCamera, token = "t2")
        } catch (_: ShutterException.CaptureFailed) {
            captureFailedThrown = true
        }
        assertTrue(captureFailedThrown)
        assertEquals(ShutterState.FAILED_CONSUMED, gate.record("2026-12-11")?.state)

        var secondRejected = false
        try {
            gate.claim("t3")
        } catch (_: ShutterException.AlreadyUsed) {
            secondRejected = true
        }
        assertTrue(secondRejected)
    }

    @Test
    fun deletingRevealedPhotoPreservesConsumption() = runTest {
        val store = InMemoryShutterStore(
            listOf(
                ShutterSnapshot(
                    dayKey = "2026-12-11",
                    state = ShutterState.REVEALED,
                    captureToken = "t0",
                    consumedAt = dec11,
                    timeZoneId = "UTC",
                ),
            ),
        )
        val gate = ShutterGate(store = store, clock = FixedClock(dec11), zoneProvider = { ZoneOffset.UTC })
        gate.markDeleted("2026-12-11")
        assertEquals(ShutterState.DELETED, gate.record("2026-12-11")?.state)

        var rejected = false
        try {
            gate.claim("t-after-delete")
        } catch (_: ShutterException.AlreadyUsed) {
            rejected = true
        }
        assertTrue(rejected)
    }

    @Test
    fun yesterdayPendingRevealDoesNotBlockToday() = runTest {
        val store = InMemoryShutterStore(
            listOf(
                ShutterSnapshot(
                    dayKey = "2026-12-10",
                    state = ShutterState.PENDING_REVEAL,
                    captureToken = "yesterday",
                    consumedAt = Instant.parse("2026-12-10T18:00:00Z"),
                    timeZoneId = "UTC",
                ),
            ),
        )
        val gate = ShutterGate(store = store, clock = FixedClock(dec11), zoneProvider = { ZoneOffset.UTC })
        val todayClaim = gate.claim("today-token")
        assertTrue(todayClaim.isNew)
        assertEquals("2026-12-11", todayClaim.record.dayKey)
    }
}
