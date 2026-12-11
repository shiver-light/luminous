package app.luminous

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import app.luminous.app.MainActivity
import org.junit.Rule
import org.junit.Test

class LuminousNavigationUiTest {
    @get:Rule
    val composeRule = createAndroidComposeRule<MainActivity>()

    @Test
    fun floatingNavigationSwitchesBetweenHomeJournalAndSettings() {
        composeRule.onNodeWithText("Luminous.").assertIsDisplayed()

        composeRule.onNodeWithContentDescription("时光").performClick()
        composeRule.onNodeWithText("本月尚无已显影作品。").assertIsDisplayed()

        composeRule.onNodeWithContentDescription("设置").performClick()
        composeRule.onNodeWithText("INSPIRATION / 灵感模式").assertIsDisplayed()

        composeRule.onNodeWithContentDescription("返回").performClick()
        composeRule.onNodeWithContentDescription("灵光").performClick()
        composeRule.onNodeWithText("Luminous.").assertIsDisplayed()
    }
}
