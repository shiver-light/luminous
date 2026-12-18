package app.luminous.navigation

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.material3.Scaffold
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import app.luminous.app.LuminousAppContainer
import app.luminous.designsystem.FloatingTabBar
import app.luminous.designsystem.LuminousCameraColors
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.features.camera.CameraScreen
import app.luminous.features.camera.CameraViewModel
import app.luminous.features.home.HomeScreen
import app.luminous.features.home.HomeViewModel
import app.luminous.features.journal.JournalScreen
import app.luminous.features.journal.JournalViewModel
import app.luminous.features.momentarchive.MomentArchiveScreen
import app.luminous.features.momentarchive.MomentArchiveViewModel
import app.luminous.features.photodetail.PhotoDetailScreen
import app.luminous.features.photodetail.PhotoDetailViewModel
import app.luminous.BuildConfig
import app.luminous.features.settings.AboutLuminousScreen
import app.luminous.features.settings.DeveloperToolsScreen
import app.luminous.features.settings.DevelopmentSettingsScreen
import app.luminous.features.settings.PairingDebugScreen
import app.luminous.features.settings.PaperSettingsScreen
import app.luminous.features.settings.ProfileSettingsScreen
import app.luminous.features.settings.ServerConnectionScreen
import app.luminous.features.settings.StorageSettingsScreen
import app.luminous.features.together.BetweenUsRouteScreen
import app.luminous.features.together.SharedPrivacySettingsScreen
import app.luminous.features.settings.AppearanceScreen
import app.luminous.features.settings.InspirationModeScreen
import app.luminous.features.settings.MomentArchiveSettingsScreen
import app.luminous.features.settings.PrivacyAndPermissionsScreen
import app.luminous.features.settings.SeasonalDevelopmentScreen
import app.luminous.features.settings.SettingsScreen
import app.luminous.features.settings.SettingsViewModel

@Composable
fun LuminousNavHost(
    container: LuminousAppContainer,
    onCameraRouteChanged: (Boolean) -> Unit = {},
    navController: NavHostController = rememberNavController(),
) {
    val backStackEntry by navController.currentBackStackEntryAsState()
    val currentRouteString = backStackEntry?.destination?.route
    val isCamera = currentRouteString == LuminousRoute.Camera.route

    val pendingPushRoute by app.luminous.core.together.PushNotificationManager.pendingRoute.collectAsState()
    LaunchedEffect(pendingPushRoute) {
        val route = pendingPushRoute ?: return@LaunchedEffect
        val st = container.togetherCoordinator.uiState.value
        when (route) {
            is app.luminous.core.together.AndroidPushRoute.Partner -> {
                if (route.pairingId == null || route.pairingId == st.pairingStatus?.pairingId) {
                    navController.navigate(LuminousRoute.BetweenUs.route) { launchSingleTop = true }
                } else {
                    navController.navigate(LuminousRoute.Home.route) { launchSingleTop = true }
                }
            }
            is app.luminous.core.together.AndroidPushRoute.Prompt,
            is app.luminous.core.together.AndroidPushRoute.PromptSelect,
            is app.luminous.core.together.AndroidPushRoute.Home, -> {
                navController.navigate(LuminousRoute.Home.route) { launchSingleTop = true }
            }
            is app.luminous.core.together.AndroidPushRoute.Artwork -> {
                if (!route.dayKey.isNullOrBlank()) {
                    navController.navigate(LuminousRoute.PhotoDetail.routeFor(route.dayKey)) { launchSingleTop = true }
                } else {
                    navController.navigate(LuminousRoute.Journal.route) { launchSingleTop = true }
                }
            }
            is app.luminous.core.together.AndroidPushRoute.Letter -> {
                if (!route.dayKey.isNullOrBlank()) {
                    navController.navigate(LuminousRoute.PhotoDetail.routeFor(route.dayKey)) { launchSingleTop = true }
                } else {
                    navController.navigate(LuminousRoute.Journal.route) { launchSingleTop = true }
                }
            }
        }
        app.luminous.core.together.PushNotificationManager.consumePendingRoute()
    }

    LaunchedEffect(isCamera) {
        onCameraRouteChanged(isCamera)
    }

    val activeTab: LuminousRoute? = when (currentRouteString) {
        LuminousRoute.Home.route -> LuminousRoute.Home
        LuminousRoute.Journal.route -> LuminousRoute.Journal
        else -> null
    }

    Scaffold(
        containerColor = if (isCamera) LuminousCameraColors.background else LuminousTheme.colors.paper,
        contentWindowInsets = WindowInsets.safeDrawing,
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
                    val homeViewModel: HomeViewModel = viewModel(factory = HomeViewModel.Factory(container))
                    HomeScreen(
                        viewModel = homeViewModel,
                        togetherCoordinator = container.togetherCoordinator,
                        onOpenCamera = { navController.navigate(LuminousRoute.Camera.route) },
                        onOpenPhotoDetail = { dayKey, target ->
                            navController.navigate(LuminousRoute.PhotoDetail.routeFor(dayKey, target))
                        },
                        onOpenSettings = { navController.navigate(LuminousRoute.Settings.route) },
                        onOpenBetweenUs = { navController.navigate(LuminousRoute.BetweenUs.route) },
                    )
                }
                composable(LuminousRoute.Camera.route) {
                    val cameraViewModel: CameraViewModel = viewModel(factory = CameraViewModel.Factory(container))
                    CameraScreen(
                        viewModel = cameraViewModel,
                        togetherCoordinator = container.togetherCoordinator,
                        onReturn = { navController.popBackStack() },
                        onOpenBetweenUs = { navController.navigate(LuminousRoute.BetweenUs.route) },
                    )
                }
                composable(LuminousRoute.Journal.route) {
                    val journalViewModel: JournalViewModel = viewModel(factory = JournalViewModel.Factory(container))
                    JournalScreen(
                        viewModel = journalViewModel,
                        onOpenSettings = { navController.navigate(LuminousRoute.Settings.route) },
                        onNavigateHome = {
                            navController.navigate(LuminousRoute.Home.route) {
                                popUpTo(LuminousRoute.Home.route) { inclusive = true }
                                launchSingleTop = true
                            }
                        },
                        onOpenPhotoDetail = { dayKey ->
                            navController.navigate(LuminousRoute.PhotoDetail.routeFor(dayKey))
                        },
                    )
                }
                composable(
                    route = LuminousRoute.PhotoDetail.PATTERN,
                    arguments = listOf(
                        navArgument(LuminousRoute.PhotoDetail.ARG_DAY_KEY) { type = NavType.StringType },
                        navArgument(LuminousRoute.PhotoDetail.ARG_TARGET) {
                            type = NavType.StringType
                            defaultValue = "mine"
                        },
                    ),
                ) { entry ->
                    val dayKey = entry.arguments?.getString(LuminousRoute.PhotoDetail.ARG_DAY_KEY).orEmpty()
                    val target = entry.arguments?.getString(LuminousRoute.PhotoDetail.ARG_TARGET) ?: "mine"
                    val detailViewModel: PhotoDetailViewModel = viewModel(
                        factory = PhotoDetailViewModel.Factory(container, dayKey),
                    )
                    PhotoDetailScreen(
                        viewModel = detailViewModel,
                        initialTarget = target,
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
                    val archiveViewModel: MomentArchiveViewModel = viewModel(
                        factory = MomentArchiveViewModel.Factory(container, dayKey),
                    )
                    MomentArchiveScreen(
                        viewModel = archiveViewModel,
                        onBack = { navController.popBackStack() },
                    )
                }
                composable(LuminousRoute.Settings.route) {
                    val settingsViewModel: SettingsViewModel = viewModel(factory = SettingsViewModel.Factory(container))
                    SettingsScreen(
                        viewModel = settingsViewModel,
                        togetherCoordinator = container.togetherCoordinator,
                        prologueCoordinator = container.prologueCoordinator,
                        onBack = { navController.popBackStack() },
                        onOpenProfile = { navController.navigate(LuminousRoute.ProfileSettings.route) },
                        onOpenAppearance = { navController.navigate(LuminousRoute.Appearance.route) },
                        onOpenInspirationMode = { navController.navigate(LuminousRoute.InspirationMode.route) },
                        onOpenDevelopment = { navController.navigate(LuminousRoute.DevelopmentSettings.route) },
                        onOpenPaper = { navController.navigate(LuminousRoute.PaperSettings.route) },
                        onOpenBetweenUs = { navController.navigate(LuminousRoute.BetweenUs.route) },
                        onOpenSharedPrivacy = { navController.navigate(LuminousRoute.SharedPrivacy.route) },
                        onOpenSeasonalDevelopment = { navController.navigate(LuminousRoute.SeasonalDevelopment.route) },
                        onOpenMomentArchiveSettings = { navController.navigate(LuminousRoute.MomentArchiveSettings.route) },
                        onOpenStorage = { navController.navigate(LuminousRoute.StorageSettings.route) },
                        onOpenPrivacy = { navController.navigate(LuminousRoute.PrivacyAndPermissions.route) },
                        onOpenAbout = { navController.navigate(LuminousRoute.AboutLuminous.route) },
                        onOpenDeveloperTools = {
                            if (BuildConfig.DEBUG) {
                                navController.navigate(LuminousRoute.DeveloperTools.route)
                            }
                        },
                        onOpenServerConnection = {
                            if (BuildConfig.DEBUG) {
                                navController.navigate(LuminousRoute.ServerConnection.route)
                            }
                        },
                        onOpenPairingDebug = {
                            if (BuildConfig.DEBUG) {
                                navController.navigate(LuminousRoute.PairingDebug.route)
                            }
                        },
                    )
                }
                composable(LuminousRoute.ProfileSettings.route) {
                    ProfileSettingsScreen(
                        togetherCoordinator = container.togetherCoordinator,
                        onBack = { navController.popBackStack() },
                    )
                }
                composable(LuminousRoute.DevelopmentSettings.route) {
                    val settingsViewModel: SettingsViewModel = viewModel(factory = SettingsViewModel.Factory(container))
                    DevelopmentSettingsScreen(
                        viewModel = settingsViewModel,
                        onBack = { navController.popBackStack() },
                        onOpenSeasonalDevelopment = { navController.navigate(LuminousRoute.SeasonalDevelopment.route) },
                    )
                }
                composable(LuminousRoute.PaperSettings.route) {
                    val settingsViewModel: SettingsViewModel = viewModel(factory = SettingsViewModel.Factory(container))
                    PaperSettingsScreen(
                        viewModel = settingsViewModel,
                        onBack = { navController.popBackStack() },
                    )
                }
                composable(LuminousRoute.StorageSettings.route) {
                    val settingsViewModel: SettingsViewModel = viewModel(factory = SettingsViewModel.Factory(container))
                    StorageSettingsScreen(
                        viewModel = settingsViewModel,
                        onBack = { navController.popBackStack() },
                    )
                }
                composable(LuminousRoute.DeveloperTools.route) {
                    if (BuildConfig.DEBUG) {
                        DeveloperToolsScreen(
                            onBack = { navController.popBackStack() },
                            onOpenServerConnection = { navController.navigate(LuminousRoute.ServerConnection.route) },
                            onOpenPairingDebug = { navController.navigate(LuminousRoute.PairingDebug.route) },
                        )
                    }
                }
                composable(LuminousRoute.Appearance.route) {
                    val settingsViewModel: SettingsViewModel = viewModel(factory = SettingsViewModel.Factory(container))
                    AppearanceScreen(
                        viewModel = settingsViewModel,
                        onBack = { navController.popBackStack() },
                    )
                }
                composable(LuminousRoute.InspirationMode.route) {
                    val settingsViewModel: SettingsViewModel = viewModel(factory = SettingsViewModel.Factory(container))
                    InspirationModeScreen(
                        viewModel = settingsViewModel,
                        onBack = { navController.popBackStack() },
                    )
                }
                composable(LuminousRoute.BetweenUs.route) {
                    BetweenUsRouteScreen(
                        coordinator = container.togetherCoordinator,
                        onBack = { navController.popBackStack() },
                        onOpenSharedPrivacy = { navController.navigate(LuminousRoute.SharedPrivacy.route) },
                    )
                }
                composable(LuminousRoute.SharedPrivacy.route) {
                    SharedPrivacySettingsScreen(
                        coordinator = container.togetherCoordinator,
                        onBack = { navController.popBackStack() },
                    )
                }
                composable(LuminousRoute.SeasonalDevelopment.route) {
                    val settingsViewModel: SettingsViewModel = viewModel(factory = SettingsViewModel.Factory(container))
                    SeasonalDevelopmentScreen(
                        viewModel = settingsViewModel,
                        onBack = { navController.popBackStack() },
                    )
                }
                composable(LuminousRoute.MomentArchiveSettings.route) {
                    val settingsViewModel: SettingsViewModel = viewModel(factory = SettingsViewModel.Factory(container))
                    MomentArchiveSettingsScreen(
                        viewModel = settingsViewModel,
                        onBack = { navController.popBackStack() },
                        onOpenPrivacy = { navController.navigate(LuminousRoute.PrivacyAndPermissions.route) },
                    )
                }
                composable(LuminousRoute.PrivacyAndPermissions.route) {
                    val settingsViewModel: SettingsViewModel = viewModel(factory = SettingsViewModel.Factory(container))
                    PrivacyAndPermissionsScreen(
                        viewModel = settingsViewModel,
                        onBack = { navController.popBackStack() },
                    )
                }
                composable(LuminousRoute.AboutLuminous.route) {
                    AboutLuminousScreen(
                        onBack = { navController.popBackStack() },
                    )
                }
                if (BuildConfig.DEBUG) {
                    composable(LuminousRoute.ServerConnection.route) {
                        ServerConnectionScreen(
                            onBack = { navController.popBackStack() },
                        )
                    }
                    composable(LuminousRoute.PairingDebug.route) {
                        PairingDebugScreen(
                            onBack = { navController.popBackStack() },
                        )
                    }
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
                        .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.small),
                )
            }
        }
    }
}
