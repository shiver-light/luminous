package app.luminous.features.momentarchive

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.luminous.core.archive.SolarPositionCalculator
import app.luminous.designsystem.LuminousArchiveColors
import app.luminous.designsystem.LuminousLayoutVariant
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.CameraOrientationMetadata
import app.luminous.models.LightPeriodSource
import app.luminous.models.MomentMetadata
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

@Composable
fun DirectionCompassBlock(
    orientation: CameraOrientationMetadata,
    compact: Boolean = false,
) {
    val colors = LuminousTheme.colors
    val variant = LuminousTheme.appearance.layoutVariant
    val accentColor = if (variant == LuminousLayoutVariant.BENTO) colors.forest else LuminousArchiveColors.champagneGold
    val az = orientation.normalizedAzimuth ?: return
    val textMeasurer = rememberTextMeasurer()

    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (compact) LuminousSpacing.small else LuminousSpacing.medium),
    ) {
        Canvas(modifier = Modifier.size(if (compact) 72.dp else 88.dp)) {
            val center = Offset(size.width / 2f, size.height / 2f)
            val radius = size.minDimension / 2f - 4.dp.toPx()

            drawCircle(
                color = colors.divider,
                radius = radius,
                center = center,
                style = Stroke(width = 1.dp.toPx()),
            )

            for (i in 0 until 24) {
                val angle = i * (2.0 * PI / 24.0) - PI / 2.0
                val isMajor = i % 6 == 0
                val tickLen = if (isMajor) 5.dp.toPx() else 2.5.dp.toPx()
                val innerR = radius - tickLen
                drawLine(
                    color = colors.forest.copy(alpha = if (isMajor) 0.85f else 0.38f),
                    start = Offset(
                        center.x + (cos(angle) * innerR).toFloat(),
                        center.y + (sin(angle) * innerR).toFloat(),
                    ),
                    end = Offset(
                        center.x + (cos(angle) * radius).toFloat(),
                        center.y + (sin(angle) * radius).toFloat(),
                    ),
                    strokeWidth = if (isMajor) 1.2.dp.toPx() else 0.8.dp.toPx(),
                )
            }

            if (!compact) {
                val cardinals = listOf(
                    "N" to -PI / 2.0,
                    "E" to 0.0,
                    "S" to PI / 2.0,
                    "W" to PI,
                )
                val labelRadius = radius - 12.dp.toPx()
                cardinals.forEach { (letter, ang) ->
                    val measured = textMeasurer.measure(
                        text = letter,
                        style = TextStyle(
                            fontSize = 8.sp,
                            color = if (letter == "N") accentColor else colors.muted,
                        ),
                    )
                    val pt = Offset(
                        center.x + (cos(ang) * labelRadius).toFloat() - measured.size.width / 2f,
                        center.y + (sin(ang) * labelRadius).toFloat() - measured.size.height / 2f,
                    )
                    drawText(measured, topLeft = pt)
                }
            }

            val rad = (az - 90.0) * PI / 180.0
            val cosA = cos(rad).toFloat()
            val sinA = sin(rad).toFloat()
            val perpX = -sinA
            val perpY = cosA

            val tipRadius = if (compact) radius - 8.dp.toPx() else radius - 19.dp.toPx()
            val headBaseRadius = tipRadius - 6.dp.toPx()
            val tailRadius = 8.dp.toPx()
            val halfWidth = 2.6.dp.toPx()

            val tip = Offset(center.x + cosA * tipRadius, center.y + sinA * tipRadius)
            val tail = Offset(center.x - cosA * tailRadius, center.y - sinA * tailRadius)
            val headLeft = Offset(
                center.x + cosA * headBaseRadius + perpX * halfWidth,
                center.y + sinA * headBaseRadius + perpY * halfWidth,
            )
            val headRight = Offset(
                center.x + cosA * headBaseRadius - perpX * halfWidth,
                center.y + sinA * headBaseRadius - perpY * halfWidth,
            )

            // Tail shaft (subtle)
            drawLine(
                color = colors.muted.copy(alpha = 0.55f),
                start = tail,
                end = center,
                strokeWidth = 1.4.dp.toPx(),
                cap = StrokeCap.Round,
            )
            // Forward shaft + directional arrowhead
            drawLine(
                color = accentColor,
                start = center,
                end = Offset(center.x + cosA * headBaseRadius, center.y + sinA * headBaseRadius),
                strokeWidth = 1.8.dp.toPx(),
                cap = StrokeCap.Round,
            )
            val arrowHead = Path().apply {
                moveTo(tip.x, tip.y)
                lineTo(headLeft.x, headLeft.y)
                lineTo(headRight.x, headRight.y)
                close()
            }
            drawPath(arrowHead, color = accentColor)
            drawCircle(color = accentColor, radius = 2.5.dp.toPx(), center = center)
        }

        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(
                    text = "${orientation.chineseDirection ?: ""} ${az.roundToInt()}°",
                    style = if (variant == LuminousLayoutVariant.DARKROOM && !compact) {
                        LuminousTypography.section
                    } else {
                        LuminousTypography.detailPrompt
                    },
                    color = colors.ink,
                )
                Text(
                    text = orientation.englishAbbreviation ?: "",
                    style = LuminousTypography.eyebrow,
                    color = accentColor,
                )
            }
            orientation.clockLabel?.let { clock ->
                Text(
                    text = clock,
                    style = LuminousTypography.caption,
                    color = colors.muted,
                )
            }
        }
    }
}

@Composable
fun CameraPerspectiveBlock(
    orientation: CameraOrientationMetadata,
    compact: Boolean = false,
) {
    val colors = LuminousTheme.colors
    val variant = LuminousTheme.appearance.layoutVariant
    val accentColor = if (variant == LuminousLayoutVariant.BENTO) colors.forest else LuminousArchiveColors.champagneGold
    val elev = orientation.elevationDegrees

    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (compact) LuminousSpacing.small else LuminousSpacing.medium),
    ) {
        Canvas(
            modifier = Modifier.size(
                width = if (compact) 72.dp else 88.dp,
                height = if (compact) 56.dp else 68.dp,
            ),
        ) {
            val center = Offset(size.width * 0.30f, size.height * 0.55f)
            drawLine(
                color = colors.divider,
                start = Offset(4f, center.y),
                end = Offset(size.width - 4f, center.y),
                strokeWidth = 1.5f,
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(5f, 5f)),
            )

            // Positive elevation points upward (-Y on Canvas)
            val rad = -elev * PI / 180.0
            val len = size.width * 0.52f
            val end = Offset(
                center.x + (cos(rad) * len).toFloat(),
                center.y + (sin(rad) * len).toFloat(),
            )
            val spread = 14.0 * PI / 180.0
            val wedge = Path().apply {
                moveTo(center.x, center.y)
                lineTo(
                    center.x + (cos(rad - spread) * len * 0.85f).toFloat(),
                    center.y + (sin(rad - spread) * len * 0.85f).toFloat(),
                )
                lineTo(
                    center.x + (cos(rad + spread) * len * 0.85f).toFloat(),
                    center.y + (sin(rad + spread) * len * 0.85f).toFloat(),
                )
                close()
            }
            drawPath(wedge, color = accentColor.copy(alpha = 0.16f))

            drawLine(
                color = accentColor,
                start = center,
                end = end,
                strokeWidth = 2.4f,
                cap = StrokeCap.Round,
            )

            rotate(degrees = (-elev).toFloat(), pivot = center) {
                drawRoundRect(
                    color = colors.forest,
                    topLeft = Offset(center.x - 10f, center.y - 7f),
                    size = Size(16f, 14f),
                    cornerRadius = CornerRadius(3f, 3f),
                    style = Stroke(width = 1.8f),
                )
            }
        }

        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(
                text = "${orientation.perspectiveCategory.chineseTitle} ${String.format("%.1f", abs(elev))}°",
                style = if (variant == LuminousLayoutVariant.DARKROOM && !compact) {
                    LuminousTypography.section
                } else {
                    LuminousTypography.detailPrompt
                },
                color = colors.ink,
            )
            if (orientation.rollReliable) {
                Text(
                    text = "画面倾斜 ${String.format("%.1f", abs(orientation.rollDegrees))}°",
                    style = LuminousTypography.caption,
                    color = colors.muted,
                )
            } else {
                Text(
                    text = orientation.perspectiveCategory.descriptionText,
                    style = LuminousTypography.caption,
                    color = colors.muted,
                )
            }
        }
    }
}

@Composable
fun LightAndHorizonBlock(moment: MomentMetadata) {
    val colors = LuminousTheme.colors
    val variant = LuminousTheme.appearance.layoutVariant
    val accentColor = if (variant == LuminousLayoutVariant.BENTO) colors.forest else LuminousArchiveColors.champagneGold
    val period = moment.lightPeriod ?: return
    val solar = moment.solar
    val loc = moment.location

    Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.Bottom,
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = period.chineseName,
                    style = if (variant == LuminousLayoutVariant.DARKROOM) LuminousTypography.section else LuminousTypography.detailPrompt,
                    color = colors.ink,
                )
                val sub = if (solar != null && moment.lightPeriodSource == LightPeriodSource.SOLAR_ELEVATION) {
                    period.englishName
                } else {
                    "${period.englishName} · 按照拍摄地时间估算"
                }
                Text(text = sub, style = LuminousTypography.eyebrow, color = colors.muted)
            }
            moment.ambientLight?.takeIf { it.source == "TYPE_LIGHT" }?.let { luxMeta ->
                Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(text = "环境照度", style = LuminousTypography.eyebrow, color = colors.muted)
                    Text(
                        text = "${luxMeta.lux.roundToInt()} lx",
                        style = LuminousTypography.control,
                        color = if (variant == LuminousLayoutVariant.DARKROOM) accentColor else colors.ink,
                    )
                }
            }
        }

        if (solar != null && loc?.latitude != null && loc.longitude != null) {
            val zoneId = remember(moment.timeZoneIdentifier) {
                runCatching { ZoneId.of(moment.timeZoneIdentifier) }.getOrElse { ZoneId.systemDefault() }
            }
            val instant = remember(moment.captureTimestampEpochMillis) {
                Instant.ofEpochMilli(moment.captureTimestampEpochMillis)
            }
            val trajectory = remember(moment.captureTimestampEpochMillis, loc.latitude, loc.longitude, moment.timeZoneIdentifier) {
                SolarPositionCalculator.dailyTrajectory(
                    instant = instant,
                    latitude = loc.latitude,
                    longitude = loc.longitude,
                    zoneId = zoneId,
                )
            }
            val dayStartMillis = remember(moment.captureTimestampEpochMillis, moment.timeZoneIdentifier) {
                ZonedDateTime.ofInstant(instant, zoneId).toLocalDate().atStartOfDay(zoneId).toInstant().toEpochMilli()
            }
            val dayFraction = ((moment.captureTimestampEpochMillis - dayStartMillis) / 86_400_000.0)
                .coerceIn(0.0, 1.0)

            Spacer(modifier = Modifier.height(2.dp))
            Canvas(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(76.dp),
            ) {
                val horizonY = size.height * 0.62f
                drawLine(
                    color = colors.divider,
                    start = Offset(0f, horizonY),
                    end = Offset(size.width, horizonY),
                    strokeWidth = 1.5f,
                )

                val curve = Path()
                trajectory.forEachIndexed { index, (fraction, elevDeg) ->
                    val x = (fraction * size.width).toFloat()
                    val y = horizonY - (elevDeg.toFloat() / 90f) * (size.height * 0.52f)
                    if (index == 0) curve.moveTo(x, y) else curve.lineTo(x, y)
                }
                drawPath(
                    path = curve,
                    color = colors.muted.copy(alpha = 0.6f),
                    style = Stroke(
                        width = 2f,
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(6f, 6f)),
                    ),
                )

                val dotX = (dayFraction * size.width).toFloat()
                val dotY = horizonY - (solar.elevationDegrees.toFloat() / 90f) * (size.height * 0.52f)
                drawCircle(color = accentColor.copy(alpha = 0.25f), radius = 11f, center = Offset(dotX, dotY))
                drawCircle(color = accentColor, radius = 5.5f, center = Offset(dotX, dotY))
            }

            val timeFormatter = remember { DateTimeFormatter.ofPattern("HH:mm") }
            val sunriseText = solar.sunriseEpochMillis?.let {
                "日出 " + Instant.ofEpochMilli(it).atZone(zoneId).format(timeFormatter)
            } ?: "极昼 / 极夜"
            val sunsetText = solar.sunsetEpochMillis?.let {
                "日落 " + Instant.ofEpochMilli(it).atZone(zoneId).format(timeFormatter)
            } ?: ""
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(text = sunriseText, style = LuminousTypography.caption, color = colors.muted)
                if (sunsetText.isNotEmpty()) {
                    Text(text = sunsetText, style = LuminousTypography.caption, color = colors.muted)
                }
            }

            val sunRel = moment.orientation?.sunRelativeAngle(solar.azimuthDegrees, solar.elevationDegrees)
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
            ) {
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(text = "太阳高度", style = LuminousTypography.eyebrow, color = colors.muted)
                    Text(
                        text = "${String.format("%.1f", solar.elevationDegrees)}°",
                        style = LuminousTypography.control,
                        color = if (variant == LuminousLayoutVariant.DARKROOM) accentColor else colors.ink,
                    )
                }
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(text = "太阳方位", style = LuminousTypography.eyebrow, color = colors.muted)
                    Text(
                        text = "${cardinalChinese(solar.azimuthDegrees)} ${solar.azimuthDegrees.roundToInt()}°",
                        style = LuminousTypography.control,
                        color = colors.ink,
                    )
                }
                if (sunRel != null) {
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(text = "镜头与太阳", style = LuminousTypography.eyebrow, color = colors.muted)
                        Text(
                            text = "${sunRel.category.chineseLabel} ${sunRel.horizontalAngleDegrees.roundToInt()}°",
                            style = LuminousTypography.control,
                            color = colors.ink,
                        )
                    }
                }
            }
        }
    }
}

private fun cardinalChinese(azimuthDegrees: Double): String {
    val norm = ((azimuthDegrees % 360.0) + 360.0) % 360.0
    val names = listOf("北", "东北", "东", "东南", "南", "西南", "西", "西北")
    val index = (((norm + 22.5) % 360.0) / 45.0).toInt()
    return names[index % 8]
}
