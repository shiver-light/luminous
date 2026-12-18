import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ksp)
}

val localProperties = Properties().apply {
    val propFile = rootProject.file("local.properties")
    if (propFile.isFile) {
        propFile.inputStream().use { load(it) }
    }
}

val keystoreProperties = Properties().apply {
    val propFile = rootProject.file("keystore.properties")
    if (propFile.isFile) {
        propFile.inputStream().use { load(it) }
    }
}

android {
    namespace = "app.luminous"
    compileSdk = 35

    defaultConfig {
        // DEV PLACEHOLDER: confirm formal applicationId and SDK levels before release
        applicationId = "app.luminous.dev"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "1.0"

        val jpushAppKey = localProperties.getProperty("JPUSH_APP_KEY")
            ?: keystoreProperties.getProperty("JPUSH_APP_KEY")
            ?: System.getenv("JPUSH_APP_KEY")
            ?: ""
        val jpushChannel = localProperties.getProperty("JPUSH_CHANNEL")
            ?: keystoreProperties.getProperty("JPUSH_CHANNEL")
            ?: System.getenv("JPUSH_CHANNEL")
            ?: "developer-default"
        val honorAppId = localProperties.getProperty("HONOR_APP_ID")
            ?: keystoreProperties.getProperty("HONOR_APP_ID")
            ?: System.getenv("HONOR_APP_ID")
            ?: ""

        manifestPlaceholders["JPUSH_PKGNAME"] = applicationId ?: "app.luminous.dev"
        manifestPlaceholders["JPUSH_APPKEY"] = jpushAppKey
        manifestPlaceholders["JPUSH_CHANNEL"] = jpushChannel
        if (honorAppId.isNotBlank()) {
            manifestPlaceholders["HONOR_APPID"] = honorAppId
        }
        buildConfigField("String", "JPUSH_APP_KEY", "\"$jpushAppKey\"")
        buildConfigField("String", "JPUSH_CHANNEL", "\"$jpushChannel\"")
        buildConfigField("String", "HONOR_APP_ID", "\"$honorAppId\"")

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    signingConfigs {
        val storePath = keystoreProperties.getProperty("storeFile")
            ?: System.getenv("LUMINOUS_KEYSTORE_PATH")
        val storePass = keystoreProperties.getProperty("storePassword")
            ?: System.getenv("LUMINOUS_KEYSTORE_PASSWORD")
        val alias = keystoreProperties.getProperty("keyAlias")
            ?: System.getenv("LUMINOUS_KEY_ALIAS")
        val keyPass = keystoreProperties.getProperty("keyPassword")
            ?: System.getenv("LUMINOUS_KEY_PASSWORD")

        if (!storePath.isNullOrBlank() && !storePass.isNullOrBlank() && !alias.isNullOrBlank() && !keyPass.isNullOrBlank()) {
            val resolvedFile = rootProject.file(storePath)
            if (resolvedFile.isFile) {
                create("release") {
                    storeFile = resolvedFile
                    storePassword = storePass
                    keyAlias = alias
                    keyPassword = keyPass
                    enableV1Signing = true
                    enableV2Signing = true
                }
            }
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
            val jpushAppKeyDebug = localProperties.getProperty("JPUSH_APP_KEY_DEBUG")
                ?: keystoreProperties.getProperty("JPUSH_APP_KEY_DEBUG")
                ?: System.getenv("JPUSH_APP_KEY_DEBUG")
                ?: ""
            manifestPlaceholders["JPUSH_PKGNAME"] = "app.luminous.dev.debug"
            manifestPlaceholders["JPUSH_APPKEY"] = jpushAppKeyDebug
            buildConfigField("String", "JPUSH_APP_KEY", "\"$jpushAppKeyDebug\"")
            buildConfigField("String", "API_ENV", "\"staging\"")
        }
        create("staging") {
            initWith(getByName("release"))
            matchingFallbacks += listOf("release")
            buildConfigField("String", "API_ENV", "\"staging\"")
        }
        release {
            isMinifyEnabled = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            buildConfigField("String", "API_ENV", "\"production\"")
            signingConfigs.findByName("release")?.let { signingConfig = it }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    sourceSets {
        getByName("staging") {
            kotlin.srcDir("src/release/kotlin")
        }
        getByName("test") {
            // Expose shared/testdata/ to JVM unit tests for cross-platform test vectors
            resources.srcDir(rootProject.file("../shared/testdata"))
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

val syncSharedResources by tasks.registering(Exec::class) {
    group = "luminous"
    description = "Sync canonical shared/ assets into Android assets/shared/ and verify manifest."
    workingDir = rootProject.file("..")
    commandLine("python3", "scripts/sync_shared.py", "--platform", "android")
}

tasks.configureEach {
    if (name == "preBuild") {
        dependsOn(syncSharedResources)
    }
}

dependencies {
    implementation("cn.jiguang.sdk:jpush:5.9.2")
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.activity.compose)

    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.graphics)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material.icons.extended)
    implementation(libs.androidx.navigation.compose)

    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.kotlinx.serialization.json)

    implementation(libs.androidx.room.runtime)
    implementation(libs.androidx.room.ktx)
    ksp(libs.androidx.room.compiler)
    implementation(libs.androidx.datastore.preferences)

    implementation(libs.androidx.camera.core)
    implementation(libs.androidx.camera.camera2)
    implementation(libs.androidx.camera.lifecycle)
    implementation(libs.androidx.camera.view)
    implementation(libs.androidx.exifinterface)
    implementation(libs.androidx.work.runtime.ktx)
    implementation(libs.zxing.core)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)

    androidTestImplementation(libs.androidx.junit)
    androidTestImplementation(libs.androidx.espresso.core)
    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)

    debugImplementation(libs.androidx.compose.ui.tooling)
    debugImplementation(libs.androidx.compose.ui.test.manifest)
}
