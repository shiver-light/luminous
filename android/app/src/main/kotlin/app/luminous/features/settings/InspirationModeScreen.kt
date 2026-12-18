package app.luminous.features.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousLayoutVariant
import app.luminous.designsystem.LuminousSelectionRow
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTopBar
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.InspirationMode

@Composable
fun InspirationModeScreen(
    viewModel: SettingsViewModel,
    onBack: () -> Unit,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    val metrics = LuminousTheme.metrics
    val variant = LuminousTheme.appearance.layoutVariant

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
    ) {
        LuminousTopBar(onBack = onBack)

        Text(
            text = "SETTINGS / CREATION",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        Text(
            text = "灵感模式",
            style = LuminousTypography.pageTitle,
            color = colors.ink,
        )
        Text(
            text = "选择每日灵光的出现方式。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.small))

        Surface(
            color = colors.surface,
            shape = RoundedCornerShape(metrics.cornerMedium),
            modifier = Modifier.fillMaxWidth(),
        ) {
            val notice = if (state.todayMode == state.settings.inspirationMode) {
                "明日继续保持 · ${state.settings.inspirationMode.title}（修改后将于次日生效）"
            } else {
                "明日生效 · ${state.settings.inspirationMode.title}（今日仍为${state.todayMode.title}）"
            }
            Text(
                text = notice,
                style = LuminousTypography.caption,
                color = colors.muted,
                modifier = Modifier.padding(LuminousSpacing.medium),
            )
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.medium))

        InspirationMode.entries.forEachIndexed { index, mode ->
            if (variant == LuminousLayoutVariant.BENTO) {
                Surface(
                    color = colors.surface,
                    shape = RoundedCornerShape(metrics.cornerMedium),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Box(modifier = Modifier.padding(horizontal = LuminousSpacing.medium)) {
                        LuminousSelectionRow(
                            title = mode.title,
                            subtitle = mode.summary,
                            selected = state.settings.inspirationMode == mode,
                            onClick = { viewModel.selectInspirationMode(mode) },
                        )
                    }
                }
            } else {
                LuminousSelectionRow(
                    title = mode.title,
                    subtitle = mode.summary,
                    selected = state.settings.inspirationMode == mode,
                    onClick = { viewModel.selectInspirationMode(mode) },
                )
                if (index < InspirationMode.entries.lastIndex) {
                    LuminousDivider(subtle = true)
                }
            }
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }
}
