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

    val keystore = System.getenv("PM_KEYSTORE")?.takeIf { it.isNotBlank() }?.let { File(it) }
    val storePass = System.getenv("PM_STORE_PASSWORD")
    val aliasName = System.getenv("PM_KEY_ALIAS")
    val keyPass = System.getenv("PM_KEY_PASSWORD")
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
