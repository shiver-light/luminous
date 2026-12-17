package app.luminous.models

enum class InspirationMode(
    val rawValue: String,
    val title: String,
    val englishName: String,
    val summary: String,
) {
    SERENDIPITY("serendipity", "随机灵感", "Serendipity", "每天一个意外相遇的命题"),
    CHOICE("choice", "自选灵感", "Choice", "从三个命题中选定今日方向"),
    FREESTYLE("freestyle", "自由灵感", "Freestyle", "把今天交给自己的直觉");

    companion object {
        fun fromRaw(value: String?): InspirationMode =
            entries.firstOrNull { it.rawValue == value } ?: CHOICE
    }
}

enum class ThemeType(
    val rawValue: String,
    val chineseName: String,
    val englishName: String,
    val group: String,
) {
    POETRY("poetry", "诗意", "POETRY", "poetry"),
    CHARACTER("character", "单字", "CHARACTER", "other"),
    COLOR("color", "色彩", "COLOR", "color"),
    COLOR_PAIR("colorPair", "双色", "COLOR PAIR", "color"),
    GEOMETRY("geometry", "几何", "GEOMETRY", "geometry"),
    LIGHT("light", "光影", "LIGHT", "light"),
    EMOTION("emotion", "情绪", "EMOTION", "emotion"),
    TEXTURE("texture", "质感", "TEXTURE", "texture"),
    SYMBOL("symbol", "符号", "SYMBOL", "symbol"),
    PERSPECTIVE("perspective", "视角", "PERSPECTIVE", "other"),
    CONSTRAINT("constraint", "限制", "CONSTRAINT", "constraint"),
    NARRATIVE("narrative", "故事", "NARRATIVE", "narrative"),
    CONTRAST("contrast", "关系", "CONTRAST", "other"),
    OBJECT("object", "物件", "OBJECT", "other"),
    WALK("walk", "偶然的散步", "A LITTLE FURTHER", "walk");

    companion object {
        fun fromRaw(value: String?): ThemeType =
            entries.firstOrNull { it.rawValue == value } ?: POETRY
    }
}

data class DailyPromptRecord(
    val dayKey: String,
    val mode: InspirationMode,
    val prompt: PhotoPrompt,
    val candidates: List<PhotoPrompt>,
    val isConfirmed: Boolean,
    val createdAtEpochMillis: Long,
) {
    val selectedPrompt: PhotoPrompt?
        get() = if (mode == InspirationMode.FREESTYLE || (mode == InspirationMode.CHOICE && !isConfirmed)) {
            null
        } else {
            prompt
        }
}
