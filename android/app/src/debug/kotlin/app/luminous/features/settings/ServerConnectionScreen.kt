package app.luminous.features.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import app.luminous.core.network.ApiEnvironment
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousSectionHeader
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTopBar
import app.luminous.designsystem.LuminousTypography

@Composable
fun ServerConnectionScreen(
    onBack: () -> Unit,
    viewModel: ServerConnectionViewModel = viewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    var showTechnicalDetails by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(colors.paper)
            .statusBarsPadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large),
    ) {
        LuminousTopBar(onBack = onBack)

        Spacer(modifier = Modifier.height(LuminousSpacing.small))
        Text(
            text = "DEVELOPER / NETWORK",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "服务器连接",
            style = LuminousTypography.pageTitle,
            color = colors.ink,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "仅用于验证本地 Mac 或 Cloudflare Tunnel 连通性。核心摄影功能完全离线可用。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
        LuminousSectionHeader(number = "01", englishTitle = "ENVIRONMENT")
        Spacer(modifier = Modifier.height(LuminousSpacing.compact))

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            ApiEnvironment.selectableDebugEnvironments.forEach { env ->
                val selected = state.selectedEnvironment == env
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (selected) colors.forest else colors.pickerTile)
                        .clickable { viewModel.selectEnvironment(env) }
                        .padding(vertical = 12.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = env.displayName,
                        style = LuminousTypography.supporting.copy(fontWeight = FontWeight.Medium),
                        color = if (selected) colors.onPrimary else colors.ink,
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(10.dp))
        Text(
            text = state.effectiveBaseUrl,
            fontFamily = FontFamily.Monospace,
            fontSize = 13.sp,
            color = colors.muted,
        )
        if (state.selectedEnvironment == ApiEnvironment.LOCAL) {
            Spacer(modifier = Modifier.height(8.dp))
            OutlinedTextField(
                value = state.customLocalUrl,
                onValueChange = { viewModel.updateCustomLocalUrl(it) },
                label = { Text("本地服务器地址（真机请填 Mac 局域网 IP）") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
        }
        Spacer(modifier = Modifier.height(4.dp))
        Text(
            text = state.selectedEnvironment.chineseDescription,
            style = LuminousTypography.caption,
            color = colors.tertiary,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
        LuminousSectionHeader(number = "02", englishTitle = "STATUS")
        Spacer(modifier = Modifier.height(LuminousSpacing.compact))

        val report = state.report
        val statusText = when {
            state.isTesting -> "正在检测..."
            report == null -> "未测试"
            report.isReachable && report.isDatabaseReady -> "已连接 · 服务与数据库就绪"
            report.isReachable -> "服务已连通 · 依赖未就绪"
            else -> "连接失败"
        }
        val statusColor = when {
            state.isTesting -> colors.filmBrown
            report == null -> colors.tertiary
            report.isReachable && report.isDatabaseReady -> colors.forest
            else -> colors.filmBrown
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier
                        .size(8.dp)
                        .clip(CircleShape)
                        .background(statusColor),
                )
                Spacer(modifier = Modifier.size(10.dp))
                Text(
                    text = statusText,
                    style = LuminousTypography.supporting.copy(fontWeight = FontWeight.Medium),
                    color = colors.ink,
                )
            }
            if (report?.latencyMs != null) {
                Text(
                    text = "${report.latencyMs} ms",
                    fontFamily = FontFamily.Monospace,
                    fontSize = 13.sp,
                    color = colors.muted,
                )
            }
        }

        if (report != null) {
            Spacer(modifier = Modifier.height(12.dp))
            LuminousDivider(subtle = true)
            Spacer(modifier = Modifier.height(12.dp))
            StatusDetailRow("数据库状态", if (report.isDatabaseReady) "就绪 (/ready)" else "未就绪")
            report.serviceVersion?.let { StatusDetailRow("服务版本", it) }
            report.serverTime?.let { StatusDetailRow("服务器时间", it) }
            report.errorMessage?.let {
                Spacer(modifier = Modifier.height(6.dp))
                Text(text = it, style = LuminousTypography.caption, color = colors.filmBrown)
            }

            Spacer(modifier = Modifier.height(10.dp))
            Text(
                text = if (showTechnicalDetails) "收起技术详情" else "展开技术详情",
                style = LuminousTypography.caption,
                color = colors.muted,
                modifier = Modifier.clickable { showTechnicalDetails = !showTechnicalDetails },
            )
            if (showTechnicalDetails) {
                Spacer(modifier = Modifier.height(8.dp))
                StatusDetailRow("HTTP 状态码", report.statusCode?.toString() ?: "-")
                StatusDetailRow("Request ID", report.requestId ?: "-")
            }
        } else {
            Spacer(modifier = Modifier.height(8.dp))
            Text(
                text = "点击下方按钮发起一次手动连通性探测。",
                style = LuminousTypography.caption,
                color = colors.muted,
            )
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
        Button(
            onClick = { viewModel.testConnection() },
            enabled = !state.isTesting,
            shape = RoundedCornerShape(10.dp),
            colors = ButtonDefaults.buttonColors(
                containerColor = colors.forest,
                contentColor = colors.onPrimary,
            ),
            modifier = Modifier
                .fillMaxWidth()
                .height(48.dp),
        ) {
            if (state.isTesting) {
                CircularProgressIndicator(
                    modifier = Modifier.size(16.dp),
                    color = colors.onPrimary,
                    strokeWidth = 2.dp,
                )
                Spacer(modifier = Modifier.size(8.dp))
            }
            Text(
                text = if (state.isTesting) "正在测试..." else "测试连接",
                style = LuminousTypography.supporting.copy(fontWeight = FontWeight.Medium),
            )
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }
}

@Composable
private fun StatusDetailRow(label: String, value: String) {
    val colors = LuminousTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 3.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Text(text = label, style = LuminousTypography.caption, color = colors.muted)
        Text(
            text = value,
            fontFamily = FontFamily.Monospace,
            fontSize = 13.sp,
            color = colors.ink,
        )
    }
}
