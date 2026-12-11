package app.luminous.features.camera

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.WbSunny
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import app.luminous.core.camera.CameraState
import app.luminous.core.camera.FocusState
import app.luminous.core.camera.LockState
import app.luminous.designsystem.LuminousCameraColors
import app.luminous.designsystem.LuminousRadius
import app.luminous.designsystem.LuminousTypography
import kotlin.math.roundToInt

@Composable
fun FocusReticleOverlay(
    cameraState: CameraState,
    onUnlock: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val reticleX = cameraState.focusReticleX
    val reticleY = cameraState.focusReticleY
    val lockBadge = cameraState.lockState.badgeText

    BoxWithConstraints(modifier = modifier.fillMaxSize()) {
        val density = LocalDensity.current
        val boxSizePx = with(density) { 52.dp.toPx() }
        val maxW = constraints.maxWidth.toFloat()
        val maxH = constraints.maxHeight.toFloat()

        if (lockBadge != null) {
            Surface(
                color = LuminousCameraColors.background.copy(alpha = 0.72f),
                border = BorderStroke(1.dp, LuminousCameraColors.accent),
                shape = RoundedCornerShape(LuminousRadius.pill),
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(bottom = 12.dp)
                    .clickable(onClick = onUnlock),
            ) {
                Text(
                    text = "$lockBadge · 轻点解锁",
                    style = LuminousTypography.eyebrow,
                    color = LuminousCameraColors.accent,
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                )
            }
        }

        if (reticleX != null && reticleY != null && cameraState.focusState != FocusState.IDLE) {
            val leftPx = (reticleX - boxSizePx / 2f).coerceIn(8f, (maxW - boxSizePx - 8f).coerceAtLeast(8f))
            val topPx = (reticleY - boxSizePx / 2f).coerceIn(8f, (maxH - boxSizePx - 8f).coerceAtLeast(8f))
            val borderColor = when (cameraState.focusState) {
                FocusState.FOCUS_FAILED -> LuminousCameraColors.secondaryText
                else -> LuminousCameraColors.accent
            }

            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.offset { IntOffset(leftPx.roundToInt(), topPx.roundToInt()) },
            ) {
                Box(
                    modifier = Modifier
                        .size(52.dp)
                        .border(1.5.dp, borderColor),
                )

                if (cameraState.capabilities.isExposureCompensationSupported) {
                    ExposureIndicatorColumn(
                        exposureEv = cameraState.exposureEv,
                        minEv = cameraState.capabilities.minExposureIndex * cameraState.capabilities.exposureStepEv,
                        maxEv = cameraState.capabilities.maxExposureIndex * cameraState.capabilities.exposureStepEv,
                    )
                }
            }
        }
    }
}

@Composable
private fun ExposureIndicatorColumn(
    exposureEv: Float,
    minEv: Float,
    maxEv: Float,
) {
    val span = (maxEv - minEv).coerceAtLeast(0.1f)
    val fraction = ((exposureEv - minEv) / span).coerceIn(0f, 1f)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(
            imageVector = Icons.Rounded.WbSunny,
            contentDescription = "曝光补偿",
            tint = LuminousCameraColors.accent,
            modifier = Modifier.size(16.dp),
        )
        Box(
            modifier = Modifier
                .width(2.dp)
                .height(48.dp)
                .background(LuminousCameraColors.accent.copy(alpha = 0.35f)),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Box(
                modifier = Modifier
                    .width(2.dp)
                    .height((48f * fraction).dp)
                    .background(LuminousCameraColors.accent),
            )
        }
        Text(
            text = String.format("%+.1f", exposureEv),
            style = LuminousTypography.eyebrow,
            color = LuminousCameraColors.accent,
        )
    }
}
