import java.util.Properties

plugins {
    id("com.android.application")
    // AGP 9 supplies Kotlin; Flutter must follow the Android plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

val releasePropertiesFile = rootProject.file("key.properties")
val releaseProperties = Properties()
val developmentRelease = providers.gradleProperty("studliDevelopmentRelease")
    .map { it.toBooleanStrict() }.getOrElse(false)
if (releasePropertiesFile.exists()) {
    releasePropertiesFile.inputStream().use { releaseProperties.load(it) }
    for (name in listOf("storeFile", "storePassword", "keyAlias", "keyPassword")) {
        require(!releaseProperties.getProperty(name).isNullOrBlank()) {
            "android/key.properties is missing $name"
        }
    }
}

// Bundles always require production credentials. Only explicitly requested
// local release APKs may use the development certificate.
gradle.taskGraph.whenReady {
    val releaseTasks = allTasks.filter { it.project == project && it.name.contains("Release") }
    if (releaseTasks.isNotEmpty() && !releasePropertiesFile.exists()) {
        val bundles = releaseTasks.any {
            it.name.equals("bundleRelease", ignoreCase = true) ||
                it.name.contains("ReleaseBundle", ignoreCase = true)
        }
        require(developmentRelease && !bundles) {
            "Production release signing is required. Configure android/key.properties. " +
                "For a local development APK only, explicitly set -PstudliDevelopmentRelease=true."
        }
    }
}

android {
    namespace = "app.studylibrary.study_library"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "app.studylibrary.study_library"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    sourceSets.getByName("test").resources.srcDir("../../test/fixtures")

    signingConfigs {
        if (releasePropertiesFile.exists()) {
            create("release") {
                storeFile = rootProject.file(releaseProperties.getProperty("storeFile"))
                storePassword = releaseProperties.getProperty("storePassword")
                keyAlias = releaseProperties.getProperty("keyAlias")
                keyPassword = releaseProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            if (providers.gradleProperty("studliGcrQa").orNull == "true" ||
                providers.environmentVariable("STUDLI_GCR_QA").orNull == "true") {
                applicationIdSuffix = ".gcrqa"
            }
        }
        release {
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = when {
                releasePropertiesFile.exists() -> signingConfigs.getByName("release")
                developmentRelease -> signingConfigs.getByName("debug")
                else -> null
            }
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
    constraints {
        implementation("com.google.guava:guava:33.7.2-android") {
            because("Patch transitive Guava temporary-file and deserialization advisories")
        }
        implementation("junit:junit:4.13.2") {
            because("Patch the transitive Android test runtime's TemporaryFolder disclosure")
        }
    }
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("com.google.android.gms:play-services-mlkit-document-scanner:16.0.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20260814")
}
