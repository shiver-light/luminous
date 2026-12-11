package app.luminous.core.sensors

import android.content.Context
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.os.SystemClock
import android.view.Surface
import app.luminous.models.AmbientLightMetadata
import app.luminous.models.CameraOrientationMetadata
import app.luminous.models.DirectionReferenceFrame
import app.luminous.models.PerspectiveThresholds
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlin.math.abs
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.hypot

data class SensorDiagnosticsSnapshot(
    val hasRotationVector: Boolean = false,
    val hasGeomagneticRotationVector: Boolean = false,
    val hasMagnetometer: Boolean = false,
    val hasAccelerometer: Boolean = false,
    val hasLightSensor: Boolean = false,
    val activeSensorSource: String = "none",
    val accuracyStatus: Int = SensorManager.SENSOR_STATUS_UNRELIABLE,
    val latestLux: Float? = null,
    val lastSampleAgeMillis: Long? = null,
    val unavailableReason: String? = null,
) {
    val accuracyLabel: String
        get() = when (accuracyStatus) {
            SensorManager.SENSOR_STATUS_ACCURACY_HIGH -> "HIGH"
            SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM -> "MEDIUM"
            SensorManager.SENSOR_STATUS_ACCURACY_LOW -> "LOW"
            else -> "UNRELIABLE"
        }
}

internal data class RotationSample(
    val matrix: FloatArray,
    val accuracy: Int,
    val elapsedRealtimeNanos: Long,
    val source: String,
)

object CameraOrientationMath {

    fun compute(
        rotationMatrix: FloatArray,
        sensorAccuracy: Int,
        isFrontCamera: Boolean,
        displayRotation: Int,
        declinationDegrees: Float?,
        sampledAtEpochMillis: Long,
        sensorSource: String,
        timeDeltaMillis: Long? = null,
    ): CameraOrientationMetadata {
        if (rotationMatrix.size < 9) {
            return CameraOrientationMetadata(
                elevationDegrees = 0.0,
                rollDegrees = 0.0,
                referenceFrame = DirectionReferenceFrame.UNAVAILABLE,
                sampledAtEpochMillis = sampledAtEpochMillis,
                isValid = false,
                rollReliable = false,
                sensorSource = sensorSource,
            )
        }

        // Rear camera looks along device -Z; front camera looks along device +Z.
        // R transforms device vector (0, 0, dz) -> world (East=X, North=Y, Up=Z).
        val dz = if (isFrontCamera) 1.0 else -1.0
        val wx = rotationMatrix[2].toDouble() * dz
        val wy = rotationMatrix[5].toDouble() * dz
        val wz = rotationMatrix[8].toDouble() * dz

        val elevationDeg = Math.toDegrees(asin(wz.coerceIn(-1.0, 1.0)))

        // World Up (0,0,1) expressed in device coordinates is (r[6], r[7], r[8]).
        val gx = rotationMatrix[6].toDouble()
        val gy = rotationMatrix[7].toDouble()
        val rollMag = hypot(gx, gy)
        val rollReliable = rollMag >= 0.15
        val rollRad = when (displayRotation) {
            Surface.ROTATION_90 -> atan2(-gy, -gx)
            Surface.ROTATION_180 -> atan2(gx, -gy)
            Surface.ROTATION_270 -> atan2(gy, gx)
            else -> atan2(-gx, gy)
        }
        val rollDeg = if (rollReliable) Math.toDegrees(rollRad) else 0.0

        val horizontalMag = hypot(wx, wy)
        val isNearVertical = abs(elevationDeg) > PerspectiveThresholds.VERTICAL_AZIMUTH_CUTOFF_DEGREES ||
            horizontalMag < PerspectiveThresholds.MIN_HORIZONTAL_PROJECTION
        val accuracyReliable = sensorAccuracy != SensorManager.SENSOR_STATUS_UNRELIABLE

        val azimuth: Double?
        val referenceFrame: DirectionReferenceFrame
        if (isNearVertical || !accuracyReliable) {
            azimuth = null
            referenceFrame = if (!accuracyReliable) {
                DirectionReferenceFrame.UNAVAILABLE
            } else if (declinationDegrees != null) {
                DirectionReferenceFrame.TRUE_NORTH
            } else {
                DirectionReferenceFrame.MAGNETIC_NORTH
            }
        } else {
            // World +X = East, +Y = Magnetic North -> clockwise azimuth from North is atan2(wx, wy).
            var magDeg = Math.toDegrees(atan2(wx, wy))
            if (declinationDegrees != null) {
                magDeg += declinationDegrees.toDouble()
                referenceFrame = DirectionReferenceFrame.TRUE_NORTH
            } else {
                referenceFrame = DirectionReferenceFrame.MAGNETIC_NORTH
            }
            val normalized = ((magDeg % 360.0) + 360.0) % 360.0
            azimuth = normalized
        }

        val headingAccuracyDeg = when (sensorAccuracy) {
            SensorManager.SENSOR_STATUS_ACCURACY_HIGH -> 10.0
            SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM -> 20.0
            SensorManager.SENSOR_STATUS_ACCURACY_LOW -> 35.0
            else -> null
        }

        return CameraOrientationMetadata(
            azimuthDegrees = azimuth,
            elevationDegrees = elevationDeg,
            rollDegrees = rollDeg,
            headingAccuracy = if (azimuth != null) headingAccuracyDeg else null,
            referenceFrame = referenceFrame,
            sampledAtEpochMillis = sampledAtEpochMillis,
            isValid = true,
            rollReliable = rollReliable,
            cameraFacing = if (isFrontCamera) "front" else "back",
            sensorSource = sensorSource,
            timeDeltaMillis = timeDeltaMillis,
        )
    }
}

class CameraOrientationMonitor(context: Context) : SensorEventListener {
    private val sensorManager = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager

    private val rotationVectorSensor = sensorManager?.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
    private val geomagneticRotationSensor = sensorManager?.getDefaultSensor(Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR)
    private val accelerometerSensor = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
    private val magneticSensor = sensorManager?.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
    private val lightSensor = sensorManager?.getDefaultSensor(Sensor.TYPE_LIGHT)

    private val useFusedRotation = rotationVectorSensor != null || geomagneticRotationSensor != null
    private val activeSource: String = when {
        rotationVectorSensor != null -> "rotation_vector"
        geomagneticRotationSensor != null -> "geomagnetic_rotation_vector"
        accelerometerSensor != null && magneticSensor != null -> "accel_magnet"
        else -> "none"
    }

    private val lock = Any()
    private val buffer = ArrayDeque<RotationSample>(MAX_BUFFER_SIZE)
    private var lastAccel = FloatArray(3)
    private var hasAccel = false
    private var lastMag = FloatArray(3)
    private var hasMag = false
    private var accelAccuracy = SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM
    private var magAccuracy = SensorManager.SENSOR_STATUS_UNRELIABLE
    private var rotationAccuracy = SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM
    private var latestLux: Float? = null
    private var latestLuxTimestampNanos: Long = 0L
    private var isRunning = false

    private val _diagnostics = MutableStateFlow(
        SensorDiagnosticsSnapshot(
            hasRotationVector = rotationVectorSensor != null,
            hasGeomagneticRotationVector = geomagneticRotationSensor != null,
            hasMagnetometer = magneticSensor != null,
            hasAccelerometer = accelerometerSensor != null,
            hasLightSensor = lightSensor != null,
            activeSensorSource = activeSource,
            unavailableReason = if (activeSource == "none") "无可用方向/磁力传感器" else null,
        ),
    )
    val diagnostics: StateFlow<SensorDiagnosticsSnapshot> = _diagnostics.asStateFlow()

    fun start() {
        val sm = sensorManager ?: return
        if (isRunning) return
        isRunning = true

        when {
            rotationVectorSensor != null -> {
                sm.registerListener(this, rotationVectorSensor, SensorManager.SENSOR_DELAY_GAME)
            }
            geomagneticRotationSensor != null -> {
                sm.registerListener(this, geomagneticRotationSensor, SensorManager.SENSOR_DELAY_GAME)
            }
            accelerometerSensor != null && magneticSensor != null -> {
                sm.registerListener(this, accelerometerSensor, SensorManager.SENSOR_DELAY_GAME)
                sm.registerListener(this, magneticSensor, SensorManager.SENSOR_DELAY_GAME)
            }
        }
        lightSensor?.let {
            sm.registerListener(this, it, SensorManager.SENSOR_DELAY_NORMAL)
        }
    }

    fun stop() {
        if (!isRunning) return
        isRunning = false
        sensorManager?.unregisterListener(this)
        synchronized(lock) {
            buffer.clear()
            hasAccel = false
            hasMag = false
            latestLux = null
            latestLuxTimestampNanos = 0L
        }
    }

    fun snapshotOrientation(
        isFrontCamera: Boolean,
        displayRotation: Int,
        location: Location? = null,
        targetElapsedNanos: Long = SystemClock.elapsedRealtimeNanos(),
        nowEpochMillis: Long = System.currentTimeMillis(),
    ): CameraOrientationMetadata? {
        val sample: RotationSample?
        synchronized(lock) {
            sample = buffer.minByOrNull { abs(it.elapsedRealtimeNanos - targetElapsedNanos) }
        }
        if (sample == null) return null

        val deltaMillis = abs(targetElapsedNanos - sample.elapsedRealtimeNanos) / 1_000_000L
        if (deltaMillis > MAX_SAMPLE_AGE_MILLIS) return null

        val declination: Float? = if (location != null) {
            GeomagneticField(
                location.latitude.toFloat(),
                location.longitude.toFloat(),
                if (location.hasAltitude()) location.altitude.toFloat() else 0f,
                nowEpochMillis,
            ).declination
        } else {
            null
        }

        return CameraOrientationMath.compute(
            rotationMatrix = sample.matrix,
            sensorAccuracy = sample.accuracy,
            isFrontCamera = isFrontCamera,
            displayRotation = displayRotation,
            declinationDegrees = declination,
            sampledAtEpochMillis = nowEpochMillis,
            sensorSource = sample.source,
            timeDeltaMillis = deltaMillis,
        )
    }

    fun snapshotAmbientLight(
        targetElapsedNanos: Long = SystemClock.elapsedRealtimeNanos(),
        nowEpochMillis: Long = System.currentTimeMillis(),
    ): AmbientLightMetadata? {
        val luxValue: Float?
        val timestampNanos: Long
        synchronized(lock) {
            luxValue = latestLux
            timestampNanos = latestLuxTimestampNanos
        }
        val lux = luxValue ?: return null
        if (timestampNanos <= 0L || lux < 0f) return null
        val ageMillis = abs(targetElapsedNanos - timestampNanos) / 1_000_000L
        if (ageMillis > MAX_LIGHT_AGE_MILLIS) return null

        return AmbientLightMetadata(
            lux = lux,
            sampledAtEpochMillis = nowEpochMillis - ageMillis,
            source = "TYPE_LIGHT",
        )
    }

    override fun onSensorChanged(event: SensorEvent) {
        when (event.sensor.type) {
            Sensor.TYPE_ROTATION_VECTOR,
            Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR -> {
                val matrix = FloatArray(9)
                SensorManager.getRotationMatrixFromVector(matrix, event.values)
                val accuracy = if (event.accuracy == SensorManager.SENSOR_STATUS_UNRELIABLE &&
                    rotationAccuracy != SensorManager.SENSOR_STATUS_UNRELIABLE
                ) {
                    rotationAccuracy
                } else {
                    event.accuracy
                }
                appendSample(
                    RotationSample(
                        matrix = matrix,
                        accuracy = accuracy,
                        elapsedRealtimeNanos = event.timestamp,
                        source = activeSource,
                    ),
                )
            }
            Sensor.TYPE_ACCELEROMETER -> {
                if (useFusedRotation) return
                synchronized(lock) {
                    System.arraycopy(event.values, 0, lastAccel, 0, 3)
                    hasAccel = true
                }
                tryEmitAccelMag(event.timestamp)
            }
            Sensor.TYPE_MAGNETIC_FIELD -> {
                if (useFusedRotation) return
                synchronized(lock) {
                    System.arraycopy(event.values, 0, lastMag, 0, 3)
                    hasMag = true
                }
                tryEmitAccelMag(event.timestamp)
            }
            Sensor.TYPE_LIGHT -> {
                val lux = event.values.firstOrNull() ?: return
                synchronized(lock) {
                    latestLux = lux
                    latestLuxTimestampNanos = event.timestamp
                }
                updateDiagnostics()
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        when (sensor?.type) {
            Sensor.TYPE_ROTATION_VECTOR,
            Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR -> rotationAccuracy = accuracy
            Sensor.TYPE_ACCELEROMETER -> accelAccuracy = accuracy
            Sensor.TYPE_MAGNETIC_FIELD -> magAccuracy = accuracy
        }
        updateDiagnostics()
    }

    private fun tryEmitAccelMag(timestampNanos: Long) {
        val accel: FloatArray
        val mag: FloatArray
        val acc: Int
        synchronized(lock) {
            if (!hasAccel || !hasMag) return
            accel = lastAccel.copyOf()
            mag = lastMag.copyOf()
            acc = minOf(accelAccuracy, magAccuracy)
        }
        val matrix = FloatArray(9)
        if (SensorManager.getRotationMatrix(matrix, null, accel, mag)) {
            appendSample(
                RotationSample(
                    matrix = matrix,
                    accuracy = acc,
                    elapsedRealtimeNanos = timestampNanos,
                    source = "accel_magnet",
                ),
            )
        }
    }

    private fun appendSample(sample: RotationSample) {
        synchronized(lock) {
            if (buffer.size >= MAX_BUFFER_SIZE) buffer.removeFirst()
            buffer.addLast(sample)
        }
        updateDiagnostics(sample)
    }

    private fun updateDiagnostics(latestSample: RotationSample? = null) {
        val sample = latestSample ?: synchronized(lock) { buffer.lastOrNull() }
        val ageMillis = sample?.let {
            (SystemClock.elapsedRealtimeNanos() - it.elapsedRealtimeNanos).coerceAtLeast(0L) / 1_000_000L
        }
        val lux = synchronized(lock) { latestLux }
        val acc = sample?.accuracy ?: if (useFusedRotation) rotationAccuracy else magAccuracy
        _diagnostics.value = _diagnostics.value.copy(
            accuracyStatus = acc,
            latestLux = lux,
            lastSampleAgeMillis = ageMillis,
            unavailableReason = when {
                activeSource == "none" -> "无可用方向/磁力传感器"
                acc == SensorManager.SENSOR_STATUS_UNRELIABLE -> "磁场干扰或未校准"
                else -> null
            },
        )
    }

    private companion object {
        const val MAX_BUFFER_SIZE = 32
        const val MAX_SAMPLE_AGE_MILLIS = 2_000L
        const val MAX_LIGHT_AGE_MILLIS = 10_000L
    }
}
