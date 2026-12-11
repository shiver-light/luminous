package app.luminous.navigation

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Scaffold
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import app.luminous.core.storage.SharedCatalogSnapshot
import app.luminous.designsystem.FloatingTabBar
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.features.camera.CameraPlaceholderScreen
import app.luminous.features.home.HomePlaceholderScreen
import app.luminous.features.journal.JournalPlaceholderScreen
import app.luminous.features.momentarchive.MomentArchivePlaceholderScreen
import app.luminous.features.photodetail.PhotoDetailPlaceholderScreen
import app.luminous.features.settings.SettingsPlaceholderScreen

@Composable
fun LuminousNavHost(
    catalogSnapshot: SharedCatalogSnapshot?,
    navController: NavHostController = rememberNavController(),
) {
    val backStackEntry by navController.currentBackStackEntryAsState()
    val currentRouteString = backStackEntry?.destination?.route

    val activeTab: LuminousRoute? = when (currentRouteString) {
        LuminousRoute.Home.route -> LuminousRoute.Home
        LuminousRoute.Journal.route -> LuminousRoute.Journal
        else -> null
    }

    Scaffold(
        containerColor = LuminousTheme.colors.paper,
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
        ) {
            NavHost(
                navController = navController,
                startDestination = LuminousRoute.Home.route,
                modifier = Modifier.fillMaxSize(),
            ) {
                composable(LuminousRoute.Home.route) {
                    HomePlaceholderScreen(
                        catalogSnapshot = catalogSnapshot,
                        onOpenCamera = { navController.navigate(LuminousRoute.Camera.route) },
                        onOpenSettings = { navController.navigate(LuminousRoute.Settings.route) },
                    )
                }
                composable(LuminousRoute.Camera.route) {
                    CameraPlaceholderScreen(
                        catalogSnapshot = catalogSnapshot,
                        onReturn = { navController.popBackStack() },
                    )
                }
                composable(LuminousRoute.Journal.route) {
                    JournalPlaceholderScreen(
                        onOpenSettings = { navController.navigate(LuminousRoute.Settings.route) },
                        onOpenSampleDetail = { dayKey ->
                            navController.navigate(LuminousRoute.PhotoDetail.routeFor(dayKey))
                        },
                    )
                }
                composable(
                    route = LuminousRoute.PhotoDetail.PATTERN,
                    arguments = listOf(navArgument(LuminousRoute.PhotoDetail.ARG_DAY_KEY) { type = NavType.StringType }),
                ) { entry ->
                    val dayKey = entry.arguments?.getString(LuminousRoute.PhotoDetail.ARG_DAY_KEY).orEmpty()
                    PhotoDetailPlaceholderScreen(
                        dayKey = dayKey,
                        onBack = { navController.popBackStack() },
                        onOpenArchive = {
                            navController.navigate(LuminousRoute.MomentArchive.routeFor(dayKey))
                        },
                    )
                }
                composable(
                    route = LuminousRoute.MomentArchive.PATTERN,
                    arguments = listOf(navArgument(LuminousRoute.MomentArchive.ARG_DAY_KEY) { type = NavType.StringType }),
                ) { entry ->
                    val dayKey = entry.arguments?.getString(LuminousRoute.MomentArchive.ARG_DAY_KEY).orEmpty()
                    MomentArchivePlaceholderScreen(
                        dayKey = dayKey,
                        onBack = { navController.popBackStack() },
                    )
                }
                composable(LuminousRoute.Settings.route) {
                    SettingsPlaceholderScreen(
                        onBack = { navController.popBackStack() },
                    )
                }
            }

            if (activeTab != null) {
                FloatingTabBar(
                    currentRoute = activeTab,
                    onSelect = { target ->
                        when (target) {
                            LuminousRoute.Camera -> navController.navigate(LuminousRoute.Camera.route)
                            LuminousRoute.Home, LuminousRoute.Journal -> {
                                if (currentRouteString != target.route) {
                                    navController.navigate(target.route) {
                                        popUpTo(LuminousRoute.Home.route) { saveState = true }
                                        launchSingleTop = true
                                        restoreState = true
                                    }
                                }
                            }
                            else -> Unit
                        }
                    },
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .navigationBarsPadding()
                        .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.small),
                )
            }
        }
    }
}
