package app.luminous.features.camera

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import app.luminous.core.storage.SharedCatalogSnapshot
import app.luminous.designsystem.LuminousCameraColors
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTypography

@Composable
fun CameraPlaceholderScreen(
    catalogSnapshot: SharedCatalogSnapshot?,
    onReturn: () -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(LuminousCameraColors.background)
            .padding(LuminousSpacing.large),
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onReturn) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                    contentDescription = "返回",
                    tint = LuminousCameraColors.primaryText,
                )
            }
            Text(
                text = "SHUTTER / 快门占位页",
                style = LuminousTypography.eyebrow,
                color = LuminousCameraColors.secondaryText,
            )
        }

        Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
            Text(
                text = "CameraX + ShutterGate 待接入",
                style = LuminousTypography.section,
                color = LuminousCameraColors.primaryText,
            )
            Text(
                text = "本阶段未申请相机权限，也不执行快门捕获。后续将在此接入 ShutterGate 原子核销与 CameraX 取景器。",
                style = LuminousTypography.supporting,
                color = LuminousCameraColors.secondaryText,
            )
            if (catalogSnapshot != null) {
                Text(
                    text = "已就绪胶片配置：${catalogSnapshot.filmPresets.joinToString { "${it.name} (ISO ${it.virtualISO})" }}",
                    style = LuminousTypography.supporting,
                    color = LuminousCameraColors.accent,
                )
            }
        }

        Spacer(modifier = Modifier)
    }
}
