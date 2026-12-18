package app.luminous.designsystem

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp

@Composable
fun LuminousDivider(
    modifier: Modifier = Modifier,
    subtle: Boolean = false,
) {
    val colors = LuminousTheme.colors
    HorizontalDivider(
        modifier = modifier,
        thickness = if (subtle) 0.5.dp else 0.75.dp,
        color = if (subtle) colors.subtleDivider.copy(alpha = 0.65f) else colors.divider.copy(alpha = 0.85f),
    )
}

@Composable
fun LuminousTopBar(
    title: String? = null,
    onBack: (() -> Unit)? = null,
    trailing: @Composable RowScope.() -> Unit = {},
) {
    val colors = LuminousTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (onBack != null) {
            IconButton(onClick = onBack) {
                Icon(
                    imageVector = LuminousIcons.Back,
                    contentDescription = "返回",
                    tint = colors.ink,
                    modifier = Modifier.size(LuminousIcons.iconSize),
                )
            }
        }
        if (title != null) {
            Text(
                text = title,
                style = LuminousTypography.section,
                color = colors.ink,
                modifier = Modifier.weight(1f),
            )
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            content = trailing,
        )
    }
}

@Composable
fun LuminousSectionHeader(
    number: String,
    englishTitle: String,
    modifier: Modifier = Modifier,
    accessibilityTitle: String? = null,
) {
    val colors = LuminousTheme.colors
    Row(
        modifier = modifier
            .fillMaxWidth()
            .padding(bottom = LuminousSpacing.small)
            .semantics {
                heading()
                if (accessibilityTitle != null) {
                    contentDescription = accessibilityTitle
                }
            },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
    ) {
        Text(
            text = "$number / $englishTitle",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
            maxLines = 1,
        )
        Box(
            modifier = Modifier
                .weight(1f)
                .height(0.75.dp)
                .background(colors.divider.copy(alpha = 0.85f)),
        )
    }
}

@Composable
fun LuminousButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val colors = LuminousTheme.colors
    Button(
        onClick = onClick,
        enabled = enabled,
        colors = ButtonDefaults.buttonColors(
            containerColor = colors.forest,
            contentColor = colors.onPrimary,
            disabledContainerColor = colors.divider,
            disabledContentColor = colors.muted,
        ),
        shape = LuminousShapes.pill,
        contentPadding = PaddingValues(horizontal = LuminousSpacing.large, vertical = 12.dp),
        modifier = modifier.heightIn(min = 48.dp),
    ) {
        Text(text = text, style = LuminousTypography.control)
    }
}

@Composable
fun LuminousTextButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    color: Color = LuminousTheme.colors.forest,
) {
    TextButton(
        onClick = onClick,
        modifier = modifier.heightIn(min = 48.dp),
    ) {
        Text(text = text, style = LuminousTypography.control, color = color)
    }
}

@Composable
fun LuminousSettingsRow(
    title: String,
    subtitle: String? = null,
    trailingValue: String? = null,
    trailingValueIsSecondary: Boolean = true,
    navigationIcon: ImageVector = LuminousIcons.Next,
    onClick: (() -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val colors = LuminousTheme.colors
    val minHeight = if (subtitle == null) 54.dp else 70.dp
    val verticalPadding = if (subtitle == null) 12.dp else 14.dp
    val rowModifier = if (onClick != null) {
        Modifier
            .fillMaxWidth()
            .heightIn(min = minHeight)
            .clickable(onClick = onClick)
            .padding(vertical = verticalPadding)
    } else {
        Modifier
            .fillMaxWidth()
            .heightIn(min = minHeight)
            .padding(vertical = verticalPadding)
    }
    Row(
        modifier = rowModifier,
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(end = LuminousSpacing.medium),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(
                text = title,
                style = LuminousTypography.control.copy(fontWeight = FontWeight.Normal),
                color = colors.ink,
            )
            if (subtitle != null) {
                Text(
                    text = subtitle,
                    style = LuminousTypography.caption,
                    color = colors.muted,
                )
            }
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
        ) {
            if (trailingValue != null) {
                Text(
                    text = trailingValue,
                    style = LuminousTypography.supporting,
                    color = if (trailingValueIsSecondary) colors.muted else colors.ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.widthIn(max = 160.dp),
                )
            }
            if (trailing != null) {
                trailing()
            } else if (onClick != null) {
                Icon(
                    imageVector = navigationIcon,
                    contentDescription = null,
                    tint = colors.muted.copy(alpha = 0.85f),
                    modifier = Modifier.size(15.dp),
                )
            }
        }
    }
}

@Composable
fun LuminousSelectionRow(
    title: String,
    subtitle: String? = null,
    selected: Boolean,
    onClick: () -> Unit,
) {
    val colors = LuminousTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .clickable(onClick = onClick)
            .padding(vertical = LuminousSpacing.compact),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(end = LuminousSpacing.medium),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(text = title, style = LuminousTypography.control, color = colors.ink)
            if (subtitle != null) {
                Text(text = subtitle, style = LuminousTypography.caption, color = colors.muted)
            }
        }
        if (selected) {
            Icon(
                imageVector = LuminousIcons.Check,
                contentDescription = "已选中",
                tint = colors.forest,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}

@Composable
fun LuminousSwitch(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
) {
    val colors = LuminousTheme.colors
    Switch(
        checked = checked,
        onCheckedChange = onCheckedChange,
        colors = SwitchDefaults.colors(
            checkedThumbColor = colors.paper,
            checkedTrackColor = colors.toggleOn,
            uncheckedThumbColor = colors.muted,
            uncheckedTrackColor = colors.moss,
            uncheckedBorderColor = colors.divider,
        ),
    )
}

@Composable
fun LuminousConfirmationDialog(
    title: String,
    message: String,
    confirmText: String,
    dismissText: String = "取消",
    isDestructive: Boolean = false,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
) {
    val colors = LuminousTheme.colors
    AlertDialog(
        onDismissRequest = onDismiss,
        shape = LuminousShapes.dialog,
        containerColor = colors.dialogBackground,
        title = {
            Text(text = title, style = LuminousTypography.section, color = colors.ink)
        },
        text = {
            Text(text = message, style = LuminousTypography.supporting, color = colors.muted)
        },
        confirmButton = {
            LuminousTextButton(
                text = confirmText,
                color = if (isDestructive) colors.danger else colors.forest,
                onClick = onConfirm,
            )
        },
        dismissButton = {
            LuminousTextButton(
                text = dismissText,
                color = colors.muted,
                onClick = onDismiss,
            )
        },
    )
}

@Composable
fun LuminousDialog(
    onDismiss: () -> Unit,
    title: @Composable () -> Unit,
    confirmButton: @Composable () -> Unit,
    dismissButton: (@Composable () -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val colors = LuminousTheme.colors
    AlertDialog(
        onDismissRequest = onDismiss,
        shape = LuminousShapes.dialog,
        containerColor = colors.dialogBackground,
        title = title,
        text = { Column(content = content) },
        confirmButton = confirmButton,
        dismissButton = dismissButton,
    )
}

@Composable
fun LuminousEmptyState(
    eyebrow: String,
    title: String,
    subtitle: String,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
    ) {
        Text(text = eyebrow, style = LuminousTypography.eyebrow, color = colors.muted)
        Text(text = title, style = LuminousTypography.section, color = colors.ink)
        Text(text = subtitle, style = LuminousTypography.supporting, color = colors.muted)
    }
}
