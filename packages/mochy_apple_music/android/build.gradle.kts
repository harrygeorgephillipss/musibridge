group = "app.mochy.apple_music"
version = "1.0.0"

buildscript {
    val kotlinVersion = "2.4.20"
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:9.3.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

plugins {
    id("com.android.library")
}

// Apple's MusicKit AARs: android/musickit-sdk/*.aar, or the folder named by the
// Gradle property `mochyMusicKitDir` (e.g. in the host app's gradle.properties).
val musicKitDir: File = (findProperty("mochyMusicKitDir") as String?)?.let { file(it) } ?: file("musickit-sdk")
val musicKitAars: List<File> = musicKitDir.listFiles { f -> f.isFile && f.extension == "aar" }?.sortedBy { it.name }.orEmpty()
val hasMusicKit = musicKitAars.isNotEmpty()

logger.lifecycle(
    if (hasMusicKit) "mochy_apple_music: building with Apple MusicKit SDK (${musicKitAars.joinToString { it.name }})"
    else "mochy_apple_music: Apple MusicKit SDK not found in $musicKitDir; Apple Music sign-in and playback are disabled in this build",
)

android {
    namespace = "app.mochy.apple_music"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin", if (hasMusicKit) "src/musickit/kotlin" else "src/nomusickit/kotlin")
        }
    }

    defaultConfig {
        minSdk = 24
        consumerProguardFiles("proguard-rules.pro")
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Libraries can't depend on local AARs directly, so compile against the
    // classes inside them. The host app packages the AARs themselves
    // (implementation(files(...)) in its app module; see docs/SETUP.md).
    musicKitAars.forEach { aar ->
        compileOnly(zipTree(aar).matching { include("classes.jar") })
    }
}
