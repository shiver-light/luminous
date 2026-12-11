package app.luminous.core.shutter

enum class ShutterState(val rawValue: String) {
    CAPTURING("capturing"),
    PROCESSING("processing"),
    PENDING_REVEAL("pendingReveal"),
    REVEALED("revealed"),
    FAILED_CONSUMED("failedConsumed"),
    DELETED("deleted");

    companion object {
        fun fromRaw(value: String): ShutterState =
            entries.firstOrNull { it.rawValue == value } ?: FAILED_CONSUMED
    }
}
