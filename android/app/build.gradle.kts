plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.yishijie.yishijie_comm"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    val compatApi23 = project.findProperty("compatApi23")?.toString()?.toBoolean() == true

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Unified applicationId with demo_ch1 so every update preserves player saves
        applicationId = "com.yishijie.comm.demo"
        // Main universal APK supports Android 7.0+ (API 24) because Flutter 3.50's
        // arm64-v8a/libflutter.so links LIBC_N (API 24) symbols; pass -PcompatApi23=true
        // to build an Android 6.0 (API 23) 32-bit armeabi-v7a compatibility APK.
        minSdk = if (compatApi23) 23 else 24
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        if (compatApi23) {
            ndk {
                abiFilters += listOf("armeabi-v7a")
            }
        }
    }


    packaging {
        jniLibs {
            // Compress & extract .so on install for broad compatibility on
            // older Android OEM installers and ~45% smaller APK size.
            useLegacyPackaging = true
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            isShrinkResources = false
            isDebuggable = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
