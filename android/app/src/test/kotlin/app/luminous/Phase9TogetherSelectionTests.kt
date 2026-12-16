package app.luminous

import app.luminous.core.shutter.CameraCapturing
import app.luminous.core.shutter.ShutterException
import app.luminous.core.shutter.ShutterGate
import app.luminous.core.shutter.ShutterSnapshot
import app.luminous.core.shutter.ShutterState
import app.luminous.core.shutter.ShutterStore
import app.luminous.core.time.Clock
import app.luminous.core.time.DayKeyProvider
import app.luminous.core.together.TogetherCoordinator
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.util.concurrent.atomic.AtomicInteger

private class TestFakeClock(var current: Instant) : Clock {
    override fun now(): Instant = current
}

private class Phase9MemShutterStore(var failInsert: Boolean = false) : ShutterStore {
    private val map = linkedMapOf<String, ShutterSnapshot>()
    override suspend fun getByDayKey(dayKey: String): ShutterSnapshot? = map[dayKey]
    override suspend fun getAll(): List<ShutterSnapshot> = map.values.toList()
    override suspend fun insertAtomic(snapshot: ShutterSnapshot) {
        if (failInsert) throw IllegalStateException("disk full")
        if (map.containsKey(snapshot.dayKey)) throw IllegalStateException("duplicate dayKey")
        map[snapshot.dayKey] = snapshot
    }

    override suspend fun updateState(dayKey: String, state: ShutterState, lastError: String?) {
        map[dayKey]?.let { map[dayKey] = it.copy(state = state, lastError = lastError) }
    }
}

private class MockCameraService : CameraCapturing {
    var preflightError: Throwable? = null
    var captureError: Throwable? = null
    val captureCalls = AtomicInteger(0)

    override suspend fun preflight() {
        preflightError?.let { throw it }
    }

    override suspend fun capture(): ByteArray {
        captureCalls.incrementAndGet()
        captureError?.let { throw it }
        return "mock-jpeg".toByteArray()
    }
}

class Phase9TogetherSelectionTests {
    @Test
    fun `ten concurrent captures invoke camera at most once`() = runBlocking {
        val clock = TestFakeClock(Instant.parse("2026-12-16T08:00:00Z"))
        val store = Phase9MemShutterStore()
        val gate = ShutterGate(store = store, clock = clock, dayKeys = DayKeyProvider { ZoneId.of("Asia/Shanghai") })
        val camera = MockCameraService()

        val results = (1..10).map {
            async { runCatching { gate.capture(camera) } }
        }.awaitAll()

        assertEquals(1, results.count { it.isSuccess })
        assertEquals(1, camera.captureCalls.get())
    }

    @Test
    fun `permission and claim failures invoke camera zero times and capture failure consumes shutter`() = runBlocking {
        val clock = TestFakeClock(Instant.parse("2026-12-16T08:00:00Z"))
        val store = Phase9MemShutterStore()
        val gate = ShutterGate(store = store, clock = clock, dayKeys = DayKeyProvider { ZoneId.of("Asia/Shanghai") })
        val camera = MockCameraService().apply { preflightError = ShutterException.CameraUnavailable }

        val resPerm = runCatching { gate.capture(camera) }
        assertTrue(resPerm.exceptionOrNull() is ShutterException.CameraUnavailable)
        assertEquals(0, camera.captureCalls.get())

        val failingStore = Phase9MemShutterStore(failInsert = true)
        val failingGate = ShutterGate(store = failingStore, clock = clock)
        val resClaim = runCatching { failingGate.capture(MockCameraService()) }
        assertTrue(resClaim.exceptionOrNull() is ShutterException.ClaimFailed)

        camera.preflightError = null
        camera.captureError = IllegalStateException("hardware error")
        val resCap = runCatching { gate.capture(camera) }
        assertTrue(resCap.exceptionOrNull() is ShutterException.CaptureFailed)
        assertEquals(1, camera.captureCalls.get())

        camera.captureError = null
        val resRetry = runCatching { gate.capture(camera) }
        assertTrue(resRetry.exceptionOrNull() is ShutterException.AlreadyUsed)
        assertEquals(1, camera.captureCalls.get())

        // Next local day gets independent eligibility
        clock.current = Instant.parse("2026-12-17T08:00:00Z")
        val nextDay = runCatching { gate.capture(camera) }
        assertTrue(nextDay.isSuccess)
        assertEquals(2, camera.captureCalls.get())
    }

    @Test
    fun `eligibility checks block when personal shot confirmed or across time pending`() {
        assertTrue(TogetherCoordinator.isLocallyEligibleToday(false, false, false))
        assertFalse(TogetherCoordinator.isLocallyEligibleToday(true, false, false))
        assertFalse(TogetherCoordinator.isLocallyEligibleToday(false, true, false))
        assertFalse(TogetherCoordinator.isLocallyEligibleToday(false, false, true))
    }
}
