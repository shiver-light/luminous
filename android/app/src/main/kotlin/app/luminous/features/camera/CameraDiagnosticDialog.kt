package app.luminous.features.camera

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import app.luminous.core.camera.CameraDiagnosticReport
import app.luminous.core.camera.CameraState
import app.luminous.core.sensors.SensorDiagnosticsSnapshot
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.CameraOrientationMetadata

@Composable
fun CameraDiagnosticDialog(
    cameraState: CameraState,
    sensorDiagnostics: SensorDiagnosticsSnapshot? = null,
    orientationSnapshot: CameraOrientationMetadata? = null,
    locationPermissionGranted: Boolean = false,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val colors = LuminousTheme.colors
    val reportText = CameraDiagnosticReport(
        state = cameraState,
        sensorDiagnostics = sensorDiagnostics,
        orientationSnapshot = orientationSnapshot,
        locationPermissionGranted = locationPermissionGranted,
    ).formatReport()

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = colors.paper,
        title = {
            Text(text = "Camera Diagnostics (Debug)", style = LuminousTypography.section, color = colors.ink)
        },
        text = {
            Text(
                text = reportText,
                style = LuminousTypography.supporting,
                color = colors.ink,
                modifier = Modifier.verticalScroll(rememberScrollState()),
            )
        },
        confirmButton = {
            TextButton(onClick = {
                val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                clipboard.setPrimaryClip(ClipData.newPlainText("Camera Diagnostics", reportText))
                onDismiss()
            }) {
                Text("复制报告", color = colors.forest)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text("关闭", color = colors.muted)
            }
        },
    )
}
