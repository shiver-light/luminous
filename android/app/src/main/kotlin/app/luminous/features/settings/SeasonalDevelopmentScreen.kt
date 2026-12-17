package app.luminous.features.settings

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.core.seasonal.SeasonalDevelopmentMode
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTopBar
import app.luminous.designsystem.LuminousTypography

@Composable
fun SeasonalDevelopmentScreen(
    viewModel: SettingsViewModel,
    onBack: () -> Unit,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    val selectedMode = state.settings.seasonalDevelopmentMode

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
    ) {
        LuminousTopBar(onBack = onBack)
        Spacer(modifier = Modifier.height(LuminousSpacing.small))

        Text(
            text = "SEASONAL DEVELOPMENT",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "季节显影",
            style = LuminousTypography.pageTitle,
            color = colors.ink,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.large))

        SeasonalDevelopmentMode.entries.forEachIndexed { index, mode ->
            if (index > 0) {
                LuminousDivider(subtle = true)
            }
            val isSelected = selectedMode == mode
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable { viewModel.selectSeasonalDevelopmentMode(mode) }
                    .semantics { selected = isSelected }
                    .padding(vertical = 18.dp),
                verticalAlignment = Alignment.Top,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .padding(end = 16.dp),
                ) {
                    Text(
                        text = mode.titleZh,
                        style = LuminousTypography.control.copy(fontSize = 17.sp),
                        color = colors.ink,
                    )
                    Spacer(modifier = Modifier.height(4.dp))
                    Text(
                        text = mode.subtitleZh,
                        style = LuminousTypography.caption.copy(fontSize = 13.sp),
                        color = colors.muted,
                    )
                    if (mode == SeasonalDevelopmentMode.NATURAL) {
                        Spacer(modifier = Modifier.height(4.dp))
                        Text(
                            text = "无法获取气温时，将根据季节与时间模拟。",
                            style = LuminousTypography.caption.copy(fontSize = 12.sp),
                            color = colors.tertiary,
                        )
                    }
                }
                if (isSelected) {
                    Icon(
                        imageVector = Icons.Rounded.Check,
                        contentDescription = "已选中",
                        tint = colors.forest,
                        modifier = Modifier
                            .padding(top = 4.dp)
                            .size(18.dp),
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        Text(
            text = "冬天留下绿色，夏天留下紫色。\n季节也参与了这张照片。",
            style = LuminousTypography.caption.copy(
                fontSize = 13.sp,
                lineHeight = 20.sp,
            ),
            color = colors.tertiary,
        )
    }
}
