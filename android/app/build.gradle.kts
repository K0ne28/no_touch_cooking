import java.net.URI
import java.util.zip.ZipInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.no_touch_cooking"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.no_touch_cooking"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // MediaPipe Tasks benötigt mindestens API 24.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    androidResources {
        // MediaPipe lädt Modelle per memory-mapping, daher unkomprimiert ablegen.
        noCompress += "task"
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    val cameraxVersion = "1.7.0"
    implementation("androidx.camera:camera-core:$cameraxVersion")
    implementation("androidx.camera:camera-camera2:$cameraxVersion")
    implementation("androidx.camera:camera-lifecycle:$cameraxVersion")
    implementation("androidx.camera:camera-view:$cameraxVersion")
    implementation("com.google.mediapipe:tasks-vision:1.2.3")
    implementation("com.alphacephei:vosk-android:0.3.75")
}

// Deutsches Vosk-Modell, ebenfalls nicht eingecheckt. Eigener Ordner, weil der
// MediaPipe-Download fremde Dateien aus "assets/models" löscht.
val voskModelName = "vosk-model-small-de-0.15"
val voskAssetDir = layout.projectDirectory.dir("src/main/assets/vosk")

val downloadVoskModel by tasks.registering {
    inputs.property("model", voskModelName)
    outputs.dir(voskAssetDir)
    doLast {
        val target = voskAssetDir.dir(voskModelName).asFile
        if (target.exists()) return@doLast
        val root = voskAssetDir.asFile
        root.deleteRecursively()
        val partial = File(root, "$voskModelName.part")
        ZipInputStream(URI("https://alphacephei.com/vosk/models/$voskModelName.zip").toURL().openStream()).use { zip ->
            generateSequence { zip.nextEntry }.filterNot { it.isDirectory }.forEach { entry ->
                // Das Archiv enthält einen Ordner mit dem Modellnamen, der hier wegfällt.
                val file = File(partial, entry.name.substringAfter('/'))
                file.parentFile.mkdirs()
                file.outputStream().use { output -> zip.copyTo(output) }
            }
        }
        check(partial.renameTo(target)) { "Vosk-Modell konnte nicht nach $target verschoben werden" }
    }
}

// Die MediaPipe-Modelle werden nicht eingecheckt, sondern beim ersten Build heruntergeladen.
val mediapipeModelDir = layout.projectDirectory.dir("src/main/assets/models")
val mediapipeModels = mapOf(
    "gesture_recognizer.task" to
        "https://storage.googleapis.com/mediapipe-models/gesture_recognizer/gesture_recognizer/float16/latest/gesture_recognizer.task",
    "pose_landmarker_lite.task" to
        "https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_lite/float16/latest/pose_landmarker_lite.task",
    "pose_landmarker_full.task" to
        "https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_full/float16/latest/pose_landmarker_full.task",
    "face_landmarker.task" to
        "https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/latest/face_landmarker.task",
)

val downloadMediapipeModels by tasks.registering {
    inputs.property("models", mediapipeModels.toString())
    outputs.dir(mediapipeModelDir)
    doLast {
        // Nicht mehr benötigte Modelle entfernen, damit sie nicht in der APK landen.
        mediapipeModelDir.asFile.listFiles()?.filter { it.name !in mediapipeModels.keys }?.forEach { it.delete() }
        mediapipeModels.forEach { (name, url) ->
            val target = mediapipeModelDir.file(name).asFile
            if (!target.exists()) {
                target.parentFile.mkdirs()
                val partial = File(target.parentFile, "$name.part")
                URI(url).toURL().openStream().use { input ->
                    partial.outputStream().use { output -> input.copyTo(output) }
                }
                partial.renameTo(target)
            }
        }
    }
}

tasks.named("preBuild") { dependsOn(downloadMediapipeModels, downloadVoskModel) }
