import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.simplefinancialplanner.simple_financial_planner"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // PERMANENT Application ID - JANGAN DIUBAH agar update APK menimpa data SQLite lama tanpa hilang
        applicationId = "com.simplefinancialplanner.app"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Hanya simpan tabel string ID & EN (buang 70+ bahasa bawaan AndroidX yang tak dipakai)
        resourceConfigurations += listOf("in", "id", "en")
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    packaging {
        jniLibs {
            // Kompresi .so (libflutter.so, libapp.so, libsqlite3.so) di dalam APK
            // untuk memangkas ukuran unduhan >50% tanpa mengurangi 1 piksel pun kualitas grafis/fitur.
            useLegacyPackaging = true
        }
        resources {
            excludes += listOf(
                "META-INF/LICENSE*",
                "META-INF/NOTICE*",
                "META-INF/*.version",
                "META-INF/AL2.0",
                "META-INF/LGPL2.1",
                "DebugProbesKt.bin",
                "kotlin-tooling-metadata.json",
                "pipes-fork-server-default-log4j2.xml",
                "org/apache/tika/mime/**",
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

// Samakan versionCode antara APK Universal dan Split-per-ABI (hilangkan offset +1000/+2000/+4000)
// memakai API resmi AGP 9.0 (androidComponents) agar auto-update & timpa install lintas APK konsisten.
androidComponents {
    onVariants { variant ->
        val unifiedCode = flutter.versionCode
        variant.outputs.forEach { output ->
            output.versionCode.set(unifiedCode)
        }
    }
}
