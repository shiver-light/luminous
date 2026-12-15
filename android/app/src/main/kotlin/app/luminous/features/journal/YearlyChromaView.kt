package app.luminous.features.journal

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.luminous.core.chroma.ChromaSignature
import app.luminous.designsystem.ChromaArchiveCard
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousIcons
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import java.time.YearMonth

@Composable
fun YearlyChromaView(
    year: Int,
    entries: Map<String, ChromaSignature>,
    yearlyChroma: ChromaSignature?,
    daysCount: Int,
    todayDayKey: String,
    onOpenDayKey: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    var inspectedDayKey by remember(year) { mutableStateOf<String?>(null) }
    val rowTicks = remember { setOf(1, 5, 10, 15, 20, 25, 31) }

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                text = year.toString(),
                style = LuminousTypography.pageTitle.copy(fontSize = 32.sp),
                color = colors.ink,
            )
            Text(
                text = "IN COLOR",
                style = LuminousTypography.eyebrow.copy(letterSpacing = 1.4.sp),
                color = colors.muted,
            )
        }

        BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
            val labelWidth = 22.dp
            val spacing = 2.dp
            val cellSize = ((maxWidth - labelWidth - spacing * 12) / 12f).coerceAtLeast(8.dp)

            Column(verticalArrangement = Arrangement.spacedBy(spacing)) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(spacing),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Spacer(modifier = Modifier.width(labelWidth))
                    for (m in 1..12) {
                        Text(
                            text = String.format("%02d", m),
                            style = LuminousTypography.mono.copy(fontSize = 9.sp),
                            color = colors.muted,
                            modifier = Modifier.width(cellSize),
                        )
                    }
                }

                for (day in 1..31) {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(spacing),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = if (day in rowTicks) String.format("%02d", day) else "",
                            style = LuminousTypography.mono.copy(fontSize = 9.sp),
                            color = colors.muted,
                            modifier = Modifier.width(labelWidth),
                        )
                        for (month in 1..12) {
                            val maxDay = YearMonth.of(year, month).lengthOfMonth()
                            if (day <= maxDay) {
                                val key = String.format("%04d-%02d-%02d", year, month, day)
                                val sig = if (key <= todayDayKey) entries[key] else null
                                Box(
                                    modifier = Modifier
                                        .size(cellSize)
                                        .background(sig?.composeColor ?: colors.surface.copy(alpha = 0.45f))
                                        .then(
                                            if (inspectedDayKey == key) {
                                                Modifier.border(1.dp, colors.ink)
                                            } else {
                                                Modifier
                                            },
                                        )
                                        .clickable(enabled = sig != null) { inspectedDayKey = key }
                                        .semantics {
                                            contentDescription = if (sig != null) "$key，${sig.colorNameZh}" else "$key，无记录"
                                        },
                                )
                            } else {
                                Spacer(modifier = Modifier.size(cellSize))
                            }
                        }
                    }
                }
            }
        }

        inspectedDayKey?.let { key ->
            val sig = entries[key]
            if (sig != null) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onOpenDayKey(key) }
                        .padding(vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(28.dp)
                            .background(sig.composeColor)
                            .border(0.5.dp, colors.divider.copy(alpha = 0.6f)),
                    )
                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        Text(
                            text = "${key.replace("-", ".")} · ${sig.colorNameZh}",
                            style = LuminousTypography.supporting,
                            color = colors.ink,
                        )
                        Text(
                            text = "${sig.colorNameEn} · ${sig.representativeHex}",
                            style = LuminousTypography.mono.copy(fontSize = 11.sp, fontFamily = FontFamily.Monospace),
                            color = colors.muted,
                        )
                    }
                    Icon(
                        imageVector = LuminousIcons.ArrowUpRight,
                        contentDescription = "查看作品",
                        tint = colors.muted,
                        modifier = Modifier.size(16.dp),
                    )
                }
            }
        }

        if (yearlyChroma != null && daysCount > 0) {
            LuminousDivider(subtle = true)
            Text(
                text = "COLOR OF THE YEAR",
                style = LuminousTypography.eyebrow.copy(letterSpacing = 1.3.sp),
                color = colors.muted,
            )
            ChromaArchiveCard(signature = yearlyChroma)
            Text(
                text = "$daysCount DAYS IN COLOR",
                style = LuminousTypography.mono.copy(fontSize = 10.sp),
                color = colors.muted,
            )
        }
    }
}
