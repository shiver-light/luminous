package app.luminous

import app.luminous.core.session.TogetherPromptCandidate
import app.luminous.core.together.CaptureSchedule
import app.luminous.core.together.PromptAssignmentResolver
import app.luminous.core.together.TogetherCaptureMode
import org.junit.Assert.assertEquals
import org.junit.Test

class Phase10SimplifiedTogetherTests {
    @Test
    fun `prompt assignment resolver handles dual prompt dual color and role rotation`() {
        val dualPrompt = TogetherPromptCandidate(
            promptId = "sh_dual_04",
            promptTitle = "光影",
            englishTitle = "LIGHT AND SHADOW",
            promptType = "paired",
            visualSeed = 100L,
            catalogVersion = "1.0",
            firstPrompt = "光",
            secondPrompt = "影",
        )
        val assignA = PromptAssignmentResolver.resolve(dualPrompt, CaptureSchedule.ACROSS_DAYS, "uA", "uB", "uA", "A")
        val assignB = PromptAssignmentResolver.resolve(dualPrompt, CaptureSchedule.ACROSS_DAYS, "uA", "uB", "uB", "A")

        assertEquals("光", assignA.myPrompt)
        assertEquals("影", assignB.myPrompt)
        assertEquals(0, assignA.myFrameIndex)
        assertEquals(1, assignB.myFrameIndex)
        assertEquals("TODAY", assignA.myScheduledDay)
        assertEquals("TOMORROW", assignB.myScheduledDay)

        val rotatedA = PromptAssignmentResolver.resolve(dualPrompt, CaptureSchedule.SAME_DAY, "uA", "uB", "uA", "B")
        assertEquals("影", rotatedA.myPrompt)
        assertEquals(1, rotatedA.myFrameIndex)

        val colorPair = TogetherPromptCandidate(
            promptId = "sh_pair_03",
            promptTitle = "冷暖",
            englishTitle = "WARM AND COOL",
            promptType = "colorPair",
            visualSeed = 200L,
            catalogVersion = "1.0",
            colorHexA = "#D68B50",
            colorHexB = "#394762",
            firstPrompt = "暖橙",
            secondPrompt = "深蓝",
        )
        val colorA = PromptAssignmentResolver.resolve(colorPair, CaptureSchedule.SAME_DAY, "uA", "uB", "uA", "A")
        assertEquals("#D68B50", colorA.myColorHex)
        assertEquals("#394762", colorA.partnerColorHex)
        assertEquals(0, colorA.emphasizedHalf)
    }

    @Test
    fun `capture format wire names match unified server contract`() {
        assertEquals("single", TogetherCaptureMode.SAME_PROMPT.wireCaptureFormat)
        assertEquals("halfFrame", TogetherCaptureMode.TWO_HALVES.wireCaptureFormat)
        assertEquals("doubleExposure", TogetherCaptureMode.DOUBLE_EXPOSURE.wireCaptureFormat)
    }
}
