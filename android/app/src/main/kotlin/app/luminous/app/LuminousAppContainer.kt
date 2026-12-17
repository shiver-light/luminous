package app.luminous.app

import android.content.Context
import app.luminous.core.acrosstime.AcrossTimeCoordinator
import app.luminous.core.acrosstime.PairedPromptRepository
import app.luminous.core.chroma.ChromaCoordinator
import app.luminous.core.chroma.ChromaPalette
import app.luminous.core.development.RevealNotificationScheduler
import app.luminous.core.inspiration.PromptService
import app.luminous.core.inspiration.RoomPromptStore
import app.luminous.core.shutter.RoomShutterStore
import app.luminous.core.shutter.ShutterGate
import app.luminous.core.storage.PhotoStorageService
import app.luminous.core.storage.SharedAssetLoader
import app.luminous.core.storage.SharedCatalogSnapshot
import app.luminous.core.storage.UserPreferencesRepository
import app.luminous.core.storage.db.LuminousDatabase
import app.luminous.core.time.DayKeyProvider
import app.luminous.core.time.SystemClock
import app.luminous.core.together.TogetherCoordinator
import app.luminous.features.journal.TimeExceptionContentStore
import app.luminous.features.prologue.PrologueCoordinator
import app.luminous.models.PhotoPrompt
import java.io.File

class LuminousAppContainer(context: Context) {
    val appContext: Context = context.applicationContext

    val database: LuminousDatabase = LuminousDatabase.getInstance(appContext)
    val assetLoader: SharedAssetLoader = SharedAssetLoader(appContext)
    val preferences: UserPreferencesRepository = UserPreferencesRepository(appContext)
    val photoStorage: PhotoStorageService = PhotoStorageService(File(appContext.filesDir, "luminous_photos"))
    val revealScheduler: RevealNotificationScheduler = RevealNotificationScheduler(appContext)
    val timeExceptionContentStore: TimeExceptionContentStore by lazy { TimeExceptionContentStore.create(appContext) }
    val prologueCoordinator: PrologueCoordinator by lazy { PrologueCoordinator.create(appContext) }
    val clock = SystemClock
    val dayKeys = DayKeyProvider()

    val catalogSnapshot: SharedCatalogSnapshot? by lazy {
        runCatching { assetLoader.loadSnapshot() }.getOrNull()
    }

    val prompts: List<PhotoPrompt> by lazy {
        runCatching { assetLoader.loadPrompts() }.getOrElse {
            listOf(
                PhotoPrompt(id = "fallback-01", title = "平凡中的微光", hint = "寻找日常里悄悄亮起的地方。", type = "poetry"),
                PhotoPrompt(id = "fallback-02", title = "时间的褶皱", hint = "留意一件事物留下的岁月痕迹。", type = "poetry"),
                PhotoPrompt(id = "fallback-03", title = "枝叶的另一面", hint = "换一个方向，看看熟悉的轮廓。", type = "poetry"),
            )
        }
    }

    val promptService: PromptService by lazy {
        PromptService(
            store = RoomPromptStore(database.dailyPromptDao()),
            prompts = prompts,
            preferredModeProvider = { preferences.currentSettings().inspirationMode },
            clock = clock,
            dayKeys = dayKeys,
        )
    }

    val shutterGate: ShutterGate by lazy {
        ShutterGate(
            store = RoomShutterStore(database.shutterDao()),
            clock = clock,
            dayKeys = dayKeys,
            promptValidator = promptService,
            acrossTimeReadyProvider = { dayKey ->
                val pending = acrossTimeCoordinator.activePendingWork(dayKey, clock.now().toEpochMilli())
                if (pending != null) {
                    true
                } else {
                    val settings = preferences.currentSettings()
                    val format = settings.captureFormat
                    if (!format.isAcrossTime) false
                    else pairedPromptRepository.selection(dayKey, format, settings.inspirationMode).confirmed
                }
            },
            captureContextReadyProvider = { dayKey ->
                val pending = acrossTimeCoordinator.activePendingWork(dayKey, clock.now().toEpochMilli())
                if (pending != null) {
                    null
                } else if (togetherCoordinator.uiState.value.isPaired) {
                    togetherCoordinator.canShootTogether(dayKey)
                } else {
                    null
                }
            },
        )
    }

    val pairedPromptRepository: PairedPromptRepository by lazy {
        PairedPromptRepository(appContext)
    }

    val timeExceptionUsageStore: app.luminous.features.journal.TimeExceptionUsageStore by lazy {
        app.luminous.features.journal.TimeExceptionUsageStore.create(appContext)
    }

    val timeExceptionDateResolver: app.luminous.features.journal.TimeExceptionDateResolver by lazy {
        val prefs = appContext.getSharedPreferences("luminous_time_exception", android.content.Context.MODE_PRIVATE)
        app.luminous.features.journal.TimeExceptionDateResolver(prefs)
    }

    val timeExceptionTextResolver: app.luminous.features.journal.TimeExceptionTextResolver by lazy {
        val prefs = appContext.getSharedPreferences("luminous_time_exception", android.content.Context.MODE_PRIVATE)
        app.luminous.features.journal.TimeExceptionTextResolver(appContext, prefs)
    }

    val acrossTimeCoordinator: AcrossTimeCoordinator by lazy {
        AcrossTimeCoordinator(database.acrossTimeWorkDao())
    }

    val chromaPalette: ChromaPalette by lazy {
        ChromaPalette.fromAssets(appContext)
    }

    val chromaCoordinator: ChromaCoordinator by lazy {
        ChromaCoordinator(
            artworkDao = database.artworkDao(),
            photoStorage = photoStorage,
            acrossTimeCoordinator = acrossTimeCoordinator,
            palette = chromaPalette,
            config = ChromaPalette.loadConfig(appContext),
            catalogProvider = { catalogSnapshot },
            todayKeyProvider = { dayKeys.key(clock.now()) },
        )
    }

    val togetherCoordinator: TogetherCoordinator by lazy {
        TogetherCoordinator(appContext).also {
            it.attachPersistence(database.artworkDao(), photoStorage)
        }
    }
}
