package app.luminous.features.photodetail

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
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
fun PhotoDetailPlaceholderScreen(
    dayKey: String,
    onBack: () -> Unit,
    onOpenArchive: () -> Unit,
) {
    val colors = LuminousTheme.colors
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(LuminousSpacing.large),
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.large),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                    contentDescription = "返回",
                    tint = colors.ink,
                )
            }
            Text(text = "作品详情 ($dayKey)", style = LuminousTypography.section, color = colors.ink)
        }
        LuminousDivider()
        Text(
            text = "Phase 1 占位页：后续接入非破坏性画质调整、撤销/重做与导出。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )
        OutlinedButton(onClick = onOpenArchive) {
            Text(text = "查看瞬间档案路由", style = LuminousTypography.control, color = colors.ink)
        }
    }
}
