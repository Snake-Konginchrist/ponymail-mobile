import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "cn.skstudio.ponymail.android"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "cn.skstudio.ponymail.android"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // 本机优先使用已有发布证书。CI 没有本地配置时才读取环境变量，避免混用两套密钥。
    val keyFile = rootProject.file("key.properties")
    val localKeys = Properties()
    if (keyFile.isFile) keyFile.inputStream().use { localKeys.load(it) }
    fun signingValue(key: String, env: String): String? =
        if (keyFile.isFile) localKeys.getProperty(key) else System.getenv(env)
    val keystore = signingValue("storeFile", "PM_KEYSTORE")?.takeIf { it.isNotBlank() }?.let { File(it) }
    val storePass = signingValue("storePassword", "PM_STORE_PASSWORD")
    val aliasName = signingValue("keyAlias", "PM_KEY_ALIAS")
    val keyPass = signingValue("keyPassword", "PM_KEY_PASSWORD")
    val signingReady = keystore != null && keystore.isAbsolute && keystore.isFile &&
        keystore.canRead() && listOf(storePass, aliasName, keyPass).none { it.isNullOrBlank() }

    val production = signingConfigs.create("release") {
        if (signingReady) {
            storeFile = keystore
            storePassword = storePass
            keyAlias = aliasName
            keyPassword = keyPass
        }
    }

    buildTypes {
        release {
            signingConfig = production
        }
    }

    // 只在执行正式构建时拒绝缺失的配置，不影响 IDE 同步和调试构建。
    if (!signingReady) {
        tasks.matching { it.name == "preReleaseBuild" }.configureEach {
            doFirst {
                throw GradleException(
                    "Release requires PM_KEYSTORE (readable absolute file path), " +
                        "PM_STORE_PASSWORD, PM_KEY_ALIAS and PM_KEY_PASSWORD."
                )
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
