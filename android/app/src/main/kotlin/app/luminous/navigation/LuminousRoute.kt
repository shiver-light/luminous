package app.luminous.navigation

sealed interface LuminousRoute {
    val route: String

    data object Home : LuminousRoute {
        override val route: String = "home"
    }

    data object Camera : LuminousRoute {
        override val route: String = "camera"
    }

    data object Journal : LuminousRoute {
        override val route: String = "journal"
    }

    data object Settings : LuminousRoute {
        override val route: String = "settings"
    }

    data object Appearance : LuminousRoute {
        override val route: String = "appearance"
    }

    data object InspirationMode : LuminousRoute {
        override val route: String = "inspiration_mode"
    }

    data object BetweenUs : LuminousRoute {
        override val route: String = "between_us"
    }

    data object SharedPrivacy : LuminousRoute {
        override val route: String = "shared_privacy"
    }

    data object SeasonalDevelopment : LuminousRoute {
        override val route: String = "seasonal_development"
    }

    data object MomentArchiveSettings : LuminousRoute {
        override val route: String = "moment_archive_settings"
    }

    data object PrivacyAndPermissions : LuminousRoute {
        override val route: String = "privacy_and_permissions"
    }

    data object AboutLuminous : LuminousRoute {
        override val route: String = "about_luminous"
    }

    data object ServerConnection : LuminousRoute {
        override val route: String = "server_connection"
    }

    data object PairingDebug : LuminousRoute {
        override val route: String = "pairing_debug"
    }

    data object ProfileSettings : LuminousRoute {
        override val route: String = "profile_settings"
    }

    data object DevelopmentSettings : LuminousRoute {
        override val route: String = "development_settings"
    }

    data object PaperSettings : LuminousRoute {
        override val route: String = "paper_settings"
    }

    data object StorageSettings : LuminousRoute {
        override val route: String = "storage_settings"
    }

    data object DeveloperTools : LuminousRoute {
        override val route: String = "developer_tools"
    }

    data class PhotoDetail(val dayKey: String, val target: String = "mine") : LuminousRoute {
        override val route: String = routeFor(dayKey, target)

        companion object {
            const val PATTERN: String = "photo_detail/{dayKey}?target={target}"
            const val ARG_DAY_KEY: String = "dayKey"
            const val ARG_TARGET: String = "target"
            fun routeFor(dayKey: String, target: String = "mine"): String = "photo_detail/$dayKey?target=$target"
        }
    }

    data class MomentArchive(val dayKey: String) : LuminousRoute {
        override val route: String = routeFor(dayKey)

        companion object {
            const val PATTERN: String = "moment_archive/{dayKey}"
            const val ARG_DAY_KEY: String = "dayKey"
            fun routeFor(dayKey: String): String = "moment_archive/$dayKey"
        }
    }
}
