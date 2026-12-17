package app.luminous.features.settings

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import app.luminous.core.auth.DisplayNameResolver
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousSwitch
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import kotlin.math.abs

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NicknameEditorSheet(
    initialNickname: String?,
    onDismiss: () -> Unit,
    onSave: (String?) -> Unit,
) {
    val colors = LuminousTheme.colors
    var draft by remember(initialNickname) {
        mutableStateOf(DisplayNameResolver.sanitizeNickname(initialNickname).orEmpty())
    }
    val hasExisting = remember(initialNickname) {
        DisplayNameResolver.sanitizeNickname(initialNickname) != null
    }
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = colors.paper,
        contentColor = colors.ink,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = LuminousSpacing.large)
                .padding(bottom = LuminousSpacing.extraLarge),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "取消",
                    style = LuminousTypography.supporting,
                    color = colors.muted,
                    modifier = Modifier.clickable(onClick = onDismiss),
                )
                Text(
                    text = "昵称",
                    style = LuminousTypography.supporting.copy(fontWeight = FontWeight.Medium),
                    color = colors.ink,
                )
                Text(
                    text = "完成",
                    style = LuminousTypography.supporting.copy(fontWeight = FontWeight.Medium),
                    color = colors.ink,
                    modifier = Modifier.clickable {
                        onSave(DisplayNameResolver.sanitizeNickname(draft))
                        onDismiss()
                    },
                )
            }

            Spacer(modifier = Modifier.height(24.dp))

            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(modifier = Modifier.weight(1f)) {
                    if (draft.isEmpty()) {
                        Text(
                            text = "未有名姓",
                            style = LuminousTypography.supporting,
                            color = colors.muted.copy(alpha = 0.6f),
                        )
                    }
                    BasicTextField(
                        value = draft,
                        onValueChange = { next ->
                            draft = next.take(24)
                        },
                        singleLine = true,
                        textStyle = LuminousTypography.supporting.copy(color = colors.ink),
                        cursorBrush = SolidColor(colors.ink),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                if (draft.isNotEmpty()) {
                    IconButton(
                        onClick = { draft = "" },
                        modifier = Modifier.size(28.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Close,
                            contentDescription = "清空",
                            tint = colors.muted,
                            modifier = Modifier.size(16.dp),
                        )
                    }
                }
            }
            Spacer(modifier = Modifier.height(8.dp))
            LuminousDivider()

            if (hasExisting) {
                Spacer(modifier = Modifier.height(24.dp))
                Text(
                    text = "清除昵称",
                    style = LuminousTypography.supporting,
                    color = colors.muted,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            onSave(null)
                            onDismiss()
                        }
                        .padding(vertical = 8.dp),
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BirthdayPickerSheet(
    initialYear: Int? = null,
    initialMonth: Int?,
    initialDay: Int?,
    initialShare: Boolean,
    isPaired: Boolean,
    onDismiss: () -> Unit,
    onSave: (Int?, Int?, Int?, Boolean) -> Unit,
) {
    val colors = LuminousTheme.colors
    val maxYear = remember { maxOf(2026, java.time.LocalDate.now().year) }
    val years = remember(maxYear) { (1920..maxYear).toList() }
    val hasExisting = remember(initialYear, initialMonth, initialDay) {
        initialMonth != null && initialDay != null &&
            DisplayNameResolver.isValidBirthday(initialMonth, initialDay, initialYear)
    }
    var selectedYear by remember(initialYear) {
        mutableIntStateOf(if (initialYear != null && initialYear in 1920..maxYear) initialYear else 1995)
    }
    var selectedMonth by remember(initialMonth) {
        mutableIntStateOf(if (initialMonth != null && initialMonth in 1..12) initialMonth else 7)
    }
    val maxDays = DisplayNameResolver.daysInMonth(selectedMonth, selectedYear)
    var selectedDay by remember(initialDay, selectedMonth, selectedYear) {
        val raw = if (initialDay != null && initialDay in 1..31) initialDay else 24
        mutableIntStateOf(raw.coerceAtMost(maxDays))
    }
    var shareBirthday by remember(initialShare) { mutableStateOf(initialShare) }
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = colors.paper,
        contentColor = colors.ink,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = LuminousSpacing.large)
                .padding(bottom = LuminousSpacing.extraLarge),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "取消",
                    style = LuminousTypography.supporting,
                    color = colors.muted,
                    modifier = Modifier.clickable(onClick = onDismiss),
                )
                Text(
                    text = "生日",
                    style = LuminousTypography.supporting.copy(fontWeight = FontWeight.Medium),
                    color = colors.ink,
                )
                Text(
                    text = "完成",
                    style = LuminousTypography.supporting.copy(fontWeight = FontWeight.Medium),
                    color = colors.ink,
                    modifier = Modifier.clickable {
                        val clamped = selectedDay.coerceAtMost(DisplayNameResolver.daysInMonth(selectedMonth, selectedYear))
                        onSave(selectedYear, selectedMonth, clamped, if (isPaired) shareBirthday else false)
                        onDismiss()
                    },
                )
            }

            Spacer(modifier = Modifier.height(16.dp))

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                WheelNumberColumn(
                    items = years,
                    selectedItem = selectedYear,
                    formatter = { "$it 年" },
                    onSelected = { newYear ->
                        selectedYear = newYear
                        val limit = DisplayNameResolver.daysInMonth(selectedMonth, newYear)
                        if (selectedDay > limit) selectedDay = limit
                    },
                    modifier = Modifier.weight(1.1f),
                )
                Spacer(modifier = Modifier.width(8.dp))
                WheelNumberColumn(
                    items = (1..12).toList(),
                    selectedItem = selectedMonth,
                    formatter = { "%02d 月".format(it) },
                    onSelected = { newMonth ->
                        selectedMonth = newMonth
                        val limit = DisplayNameResolver.daysInMonth(newMonth, selectedYear)
                        if (selectedDay > limit) selectedDay = limit
                    },
                    modifier = Modifier.weight(0.95f),
                )
                Spacer(modifier = Modifier.width(8.dp))
                WheelNumberColumn(
                    items = (1..maxDays).toList(),
                    selectedItem = selectedDay.coerceAtMost(maxDays),
                    formatter = { "%02d 日".format(it) },
                    onSelected = { selectedDay = it },
                    modifier = Modifier.weight(0.95f),
                )
            }

            if (isPaired) {
                Spacer(modifier = Modifier.height(12.dp))
                LuminousDivider()
                Spacer(modifier = Modifier.height(12.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "与对方共享生日",
                        style = LuminousTypography.supporting,
                        color = colors.ink,
                    )
                    LuminousSwitch(
                        checked = shareBirthday,
                        onCheckedChange = { shareBirthday = it },
                    )
                }
            }

            if (hasExisting) {
                Spacer(modifier = Modifier.height(16.dp))
                Text(
                    text = "清除生日",
                    style = LuminousTypography.supporting,
                    color = colors.muted,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            onSave(null, null, null, false)
                            onDismiss()
                        }
                        .padding(vertical = 8.dp),
                )
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun WheelNumberColumn(
    items: List<Int>,
    selectedItem: Int,
    formatter: (Int) -> String,
    onSelected: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    val itemHeight = 40.dp
    val initialIndex = items.indexOf(selectedItem).coerceAtLeast(0)
    val listState = rememberLazyListState(initialFirstVisibleItemIndex = initialIndex)
    val flingBehavior = rememberSnapFlingBehavior(lazyListState = listState)

    val centerIndex by remember {
        derivedStateOf {
            val info = listState.layoutInfo
            val viewportCenter = (info.viewportStartOffset + info.viewportEndOffset) / 2
            info.visibleItemsInfo.minByOrNull { abs((it.offset + it.size / 2) - viewportCenter) }?.index
                ?: initialIndex
        }
    }

    LaunchedEffect(listState.isScrollInProgress) {
        if (!listState.isScrollInProgress && centerIndex in items.indices) {
            val chosen = items[centerIndex]
            if (chosen != selectedItem) onSelected(chosen)
        }
    }

    LaunchedEffect(items.size, selectedItem) {
        val targetIdx = items.indexOf(selectedItem)
        if (targetIdx >= 0 && !listState.isScrollInProgress && targetIdx != centerIndex) {
            listState.scrollToItem(targetIdx)
        }
    }

    LazyColumn(
        state = listState,
        flingBehavior = flingBehavior,
        contentPadding = PaddingValues(vertical = itemHeight),
        modifier = modifier.height(itemHeight * 3),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        itemsIndexed(items) { index, value ->
            val distance = abs(index - centerIndex)
            val alpha = when (distance) {
                0 -> 1f
                1 -> 0.42f
                else -> 0.18f
            }
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(itemHeight)
                    .alpha(alpha)
                    .clickable { onSelected(value) },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = formatter(value),
                    style = LuminousTypography.supporting,
                    color = colors.ink,
                )
            }
        }
    }
}
