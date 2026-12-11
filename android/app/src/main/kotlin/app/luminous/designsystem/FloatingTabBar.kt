package app.luminous.designsystem

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.PhotoCamera
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import app.luminous.navigation.LuminousRoute

@Composable
fun FloatingTabBar(
    currentRoute: LuminousRoute,
    onSelect: (LuminousRoute) -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    val appearance = LuminousTheme.appearance
    val isDarkroom = appearance.navigationStyle == LuminousNavigationStyle.MINIMAL_DARK
    val isSoft = appearance.navigationStyle == LuminousNavigationStyle.SOFT_CAPSULE

    Surface(
        modifier = modifier
            .widthIn(max = 320.dp)
            .fillMaxWidth(),
        shape = RoundedCornerShape(LuminousRadius.pill),
        color = colors.navigationBackground,
        border = if (isSoft) null else BorderStroke(0.8.dp, colors.divider),
        shadowElevation = 0.dp,
    ) {
        Row(
            modifier = Modifier
                .padding(horizontal = LuminousSpacing.medium, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
        ) {
            TabItem(
                label = "灵光",
                icon = LuminousIcons.Inspiration,
                selected = currentRoute == LuminousRoute.Home,
                onClick = { onSelect(LuminousRoute.Home) },
                modifier = Modifier.weight(1f),
            )

            Box(
                modifier = Modifier.weight(1f),
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    modifier = Modifier
                        .size(52.dp)
                        .clip(CircleShape)
                        .background(if (isDarkroom) colors.paper else colors.forest)
                        .border(
                            width = 1.5.dp,
                            color = if (isDarkroom) colors.forest else colors.navigationBackground.copy(alpha = 0.85f),
                            shape = CircleShape,
                        )
                        .semantics {
                            contentDescription = "快门"
                            selected = currentRoute == LuminousRoute.Camera
                        }
                        .clickable(
                            role = Role.Tab,
                            onClick = { onSelect(LuminousRoute.Camera) },
                        ),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        imageVector = Icons.Rounded.PhotoCamera,
                        contentDescription = null,
                        tint = if (isDarkroom) colors.forest else colors.onPrimary,
                        modifier = Modifier.size(21.dp),
                    )
                }
            }

            TabItem(
                label = "时光",
                icon = LuminousIcons.Journal,
                selected = currentRoute == LuminousRoute.Journal,
                onClick = { onSelect(LuminousRoute.Journal) },
                modifier = Modifier.weight(1f),
            )
        }
    }
}

@Composable
private fun TabItem(
    label: String,
    icon: ImageVector,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    val tint = if (selected) colors.forest else colors.muted
    Column(
        modifier = modifier
            .heightIn(min = 48.dp)
            .semantics {
                contentDescription = label
                this.selected = selected
            }
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                role = Role.Tab,
                onClick = onClick,
            ),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically),
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = tint,
            modifier = Modifier.size(LuminousIcons.iconSize),
        )
        Text(
            text = label,
            style = LuminousTypography.eyebrow,
            color = tint,
            maxLines = 1,
        )
    }
}
