package app.luminous.features.home

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import app.luminous.core.storage.SharedCatalogSnapshot
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousRadius
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography

@Composable
fun HomePlaceholderScreen(
    catalogSnapshot: SharedCatalogSnapshot?,
    onOpenCamera: () -> Unit,
    onOpenSettings: () -> Unit,
) {
    val colors = LuminousTheme.colors
    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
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
                text = "Luminous.",
                style = LuminousTypography.brand,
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

        Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
            Text(
                text = "PHASE 1 · ANDROID FOUNDATION",
                style = LuminousTypography.eyebrow,
                color = colors.muted,
            )
            Text(
                text = "每天一个命题，一次快门，一首无字的诗。",
                style = LuminousTypography.prompt,
                color = colors.ink,
            )
            Text(
                text = "此页面为 Phase 1 基础架构占位页，尚未接入每日命题生成与快门状态机。",
                style = LuminousTypography.supporting,
                color = colors.muted,
            )
        }

        LuminousDivider()

        Surface(
            shape = RoundedCornerShape(LuminousRadius.medium),
            color = colors.moss,
            border = BorderStroke(1.dp, colors.divider),
            modifier = Modifier.fillMaxWidth(),
        ) {
            Column(
                modifier = Modifier.padding(LuminousSpacing.medium),
                verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
            ) {
                Text(
                    text = "SHARED RESOURCES / 公共资源校验",
                    style = LuminousTypography.eyebrow,
                    color = colors.muted,
                )
                if (catalogSnapshot != null) {
                    Text(
                        text = "灵感命题库：${catalogSnapshot.promptCount} 条",
                        style = LuminousTypography.supporting,
                        color = colors.ink,
                    )
                    Text(
                        text = "Polaroid Classics 胶片：${catalogSnapshot.filmPresets.size} 款 (${catalogSnapshot.filmPresets.joinToString { it.name }})",
                        style = LuminousTypography.supporting,
                        color = colors.ink,
                    )
                    Text(
                        text = "相纸模板：${catalogSnapshot.paperTemplateCount} 种",
                        style = LuminousTypography.supporting,
                        color = colors.ink,
                    )
                } else {
                    Text(
                        text = "未能加载 shared/ 资源，请检查同步任务。",
                        style = LuminousTypography.supporting,
                        color = colors.danger,
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.small))

        Button(
            onClick = onOpenCamera,
            colors = ButtonDefaults.buttonColors(
                containerColor = colors.forest,
                contentColor = colors.paper,
            ),
            shape = RoundedCornerShape(LuminousRadius.pill),
            contentPadding = PaddingValues(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
        ) {
            Text(text = "预览快门路由", style = LuminousTypography.control)
        }
    }
}
