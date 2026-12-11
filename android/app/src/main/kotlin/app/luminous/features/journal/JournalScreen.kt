package app.luminous.features.journal

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography

@Composable
fun JournalPlaceholderScreen(
    onOpenSettings: () -> Unit,
    onOpenSampleDetail: (String) -> Unit,
) {
    val colors = LuminousTheme.colors
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium)
            .padding(bottom = LuminousSpacing.floatingBarClearance),
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.large),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "时光",
                style = LuminousTypography.section,
                color = colors.ink,
            )
            IconButton(onClick = onOpenSettings) {
                Icon(
                    imageVector = Icons.Outlined.Settings,
                    contentDescription = "设置",
                    tint = colors.ink,
                )
            }
        }

        LuminousDivider()

        Text(
            text = "JOURNAL / 摄影日历占位页",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        Text(
            text = "尚无拍摄记录。Phase 1 不生成任何虚假历史照片。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        OutlinedButton(onClick = { onOpenSampleDetail("route-preview") }) {
            Text(text = "测试作品详情路由", style = LuminousTypography.control, color = colors.ink)
        }
    }
}
