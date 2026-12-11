package app.luminous.features.camera

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.platform.LocalViewConfiguration
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs

/**
 * Unified viewfinder gesture handler with strict priority:
 * Multi-finger pinch zoom > Vertical EV drag > Long-press AF/AE lock > Single-tap focus.
 */
@Composable
fun CameraPreviewGestureOverlay(
    isFocusReticleVisible: Boolean,
    isExposureSupported: Boolean,
    onTapFocus: (x: Float, y: Float) -> Unit,
    onLongPressLock: (x: Float, y: Float) -> Unit,
    onPinchZoomDelta: (scaleFactor: Float) -> Unit,
    onPinchZoomEnd: () -> Unit,
    onExposureDragDelta: (deltaY: Float) -> Unit,
    modifier: Modifier = Modifier,
) {
    val touchSlop = LocalViewConfiguration.current.touchSlop
    val currentReticleVisible by rememberUpdatedState(isFocusReticleVisible)
    val currentEvSupported by rememberUpdatedState(isExposureSupported)
    val currentOnTap by rememberUpdatedState(onTapFocus)
    val currentOnLongPress by rememberUpdatedState(onLongPressLock)
    val currentOnPinch by rememberUpdatedState(onPinchZoomDelta)
    val currentOnPinchEnd by rememberUpdatedState(onPinchZoomEnd)
    val currentOnEvDrag by rememberUpdatedState(onExposureDragDelta)

    Box(
        modifier = modifier
            .fillMaxSize()
            .pointerInput(Unit) {
                coroutineScope {
                    awaitEachGesture {
                        val firstDown = awaitFirstDown(requireUnconsumed = false)
                        val downPos = firstDown.position
                        var pinched = false
                        var evDragging = false
                        var longPressed = false
                        var movedTooFar = false

                        val longPressJob = launch {
                            delay(450L)
                            if (!pinched && !evDragging && !movedTooFar) {
                                longPressed = true
                                currentOnLongPress(downPos.x, downPos.y)
                            }
                        }

                        try {
                            while (true) {
                                val event = awaitPointerEvent()
                                val pressedCount = event.changes.count { it.pressed }
                                if (pressedCount == 0) break

                                if (pressedCount >= 2) {
                                    if (!pinched) {
                                        pinched = true
                                        longPressJob.cancel()
                                    }
                                    val zoomDelta = event.calculateZoom()
                                    if (abs(zoomDelta - 1f) > 0.002f) {
                                        currentOnPinch(zoomDelta)
                                    }
                                    event.changes.forEach { if (it.positionChanged()) it.consume() }
                                    continue
                                }

                                if (pinched || longPressed) {
                                    event.changes.forEach { if (it.positionChanged()) it.consume() }
                                    continue
                                }

                                val change = event.changes.first()
                                val deltaFromDown = change.position - downPos
                                val stepDelta = change.position - change.previousPosition

                                if (!evDragging && deltaFromDown.getDistance() > touchSlop) {
                                    longPressJob.cancel()
                                    if (currentReticleVisible && currentEvSupported && abs(deltaFromDown.y) > abs(deltaFromDown.x)) {
                                        evDragging = true
                                    } else {
                                        movedTooFar = true
                                    }
                                }

                                if (evDragging && abs(stepDelta.y) > 0.5f) {
                                    currentOnEvDrag(stepDelta.y)
                                    change.consume()
                                }
                            }
                        } finally {
                            longPressJob.cancel()
                            if (pinched) {
                                currentOnPinchEnd()
                            } else if (!evDragging && !longPressed && !movedTooFar) {
                                currentOnTap(downPos.x, downPos.y)
                            }
                        }
                    }
                }
            },
    )
}
