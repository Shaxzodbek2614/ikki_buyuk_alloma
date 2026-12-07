import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
// key.properties git'ga kirmaydi. U yo'q bo'lsa (yangi klon, boshqa kompyuter)
// release build debug kalit bilan imzolanadi — telefonda sinash uchun yetarli.
val hasReleaseKey = keystorePropertiesFile.exists()
if (hasReleaseKey) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
} else {
    logger.warn(
        "⚠️ android/key.properties topilmadi — release DEBUG kalit bilan imzolanadi. " +
            "Bunday AAB'ni Play Market qabul qilmaydi."
    )
}

android {
    namespace = "uz.shaxzodbek.ikki_buyuk_alloma"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications uchun (eski Android'larda java.time)
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = "11"
    }

    defaultConfig {
        applicationId = "uz.shaxzodbek.ikki_buyuk_alloma"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        // Versiya pubspec.yaml dagi `version: 1.1.0+5` dan olinadi
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = keystoreProperties["storeFile"]?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        getByName("release") {
            // R8: kod qisqartiriladi va obfuskatsiya qilinadi (Play "Optimizing DEX
            // code" talabi). Plaginlar uchun qoidalar — proguard-rules.pro da.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            signingConfig =
                if (hasReleaseKey) signingConfigs.getByName("release")
                else signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
