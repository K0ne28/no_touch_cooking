package com.example.no_touch_cooking.vision

import android.Manifest
import android.content.ContentValues
import android.content.Intent
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.content.pm.PackageManager
import android.hardware.display.DisplayManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Size
import android.view.Surface
import androidx.core.app.ActivityCompat
import androidx.core.content.FileProvider
import java.io.File
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Verbindet CameraX, MediaPipe und Flutter. Kamera und Erkennung laufen komplett
 * nativ, an Flutter gehen nur die Landmark-Ergebnisse.
 */
class VisionController(
    private val activity: FlutterActivity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL = "no_touch_cooking/vision"
        const val EVENT_CHANNEL = "no_touch_cooking/vision/results"
        private const val CAMERA_PERMISSION_REQUEST = 4201
    }

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val analysisExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val engine = LandmarkerEngine(activity.applicationContext, ::emit)

    private var eventSink: EventChannel.EventSink? = null
    private var config = VisionConfig()
    private var previewView: PreviewView? = null
    private var cameraProvider: ProcessCameraProvider? = null
    private var preview: Preview? = null
    private var analysis: ImageAnalysis? = null

    private val displayManager = activity.getSystemService(DisplayManager::class.java)
    private val displayListener = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(displayId: Int) = Unit
        override fun onDisplayRemoved(displayId: Int) = Unit
        override fun onDisplayChanged(displayId: Int) {
            val rotation = currentRotation()
            preview?.targetRotation = rotation
            analysis?.targetRotation = rotation
        }
    }

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
        displayManager.registerDisplayListener(displayListener, mainHandler)
        val initialConfig = config
        analysisExecutor.execute { engine.apply(initialConfig) }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "configure" -> {
                val newConfig = VisionConfig.fromMap(call.arguments as? Map<*, *>)
                val cameraChanged = newConfig.lensFacing != config.lensFacing ||
                    newConfig.resolution != config.resolution
                config = newConfig
                analysisExecutor.execute { engine.apply(newConfig) }
                if (cameraChanged || analysis == null) bindCamera()
                result.success(null)
            }
            "availableCameras" -> withCameraProvider { provider ->
                val lenses = buildList {
                    if (provider.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA)) add("front")
                    if (provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA)) add("back")
                }
                result.success(lenses)
            }
            "requestCameraPermission" -> requestCameraPermission(result)
            "shareFile" -> {
                try {
                    shareFile(
                        call.argument<String>("fileName") ?: "export.txt",
                        call.argument<String>("content") ?: "",
                        call.argument<String>("mimeType") ?: "text/plain",
                    )
                    result.success(null)
                } catch (e: Exception) {
                    result.error("share_failed", e.message, null)
                }
            }
            "saveFile" -> {
                try {
                    result.success(
                        saveFile(
                            call.argument<String>("fileName") ?: "export.txt",
                            call.argument<String>("content") ?: "",
                            call.argument<String>("mimeType") ?: "text/plain",
                        ),
                    )
                } catch (e: Exception) {
                    result.error("save_failed", e.message, null)
                }
            }
            "openAppSettings" -> {
                activity.startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null)),
                )
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private var pendingPermissionResult: MethodChannel.Result? = null

    private fun shareFile(fileName: String, content: String, mimeType: String) {
        val dir = File(activity.cacheDir, "shared").apply { mkdirs() }
        val file = File(dir, fileName).apply { writeText(content) }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.fileprovider", file)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = mimeType
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_SUBJECT, fileName)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        activity.startActivity(Intent.createChooser(intent, fileName))
    }

    /** Speichert die Datei im öffentlichen Download-Ordner und liefert einen Anzeigepfad. */
    private fun saveFile(fileName: String, content: String, mimeType: String): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            }
            val resolver = activity.contentResolver
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Download konnte nicht angelegt werden")
            resolver.openOutputStream(uri)?.use { it.write(content.toByteArray()) }
                ?: throw IllegalStateException("Download nicht beschreibbar")
            return "Downloads/$fileName"
        }
        val dir = activity.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: activity.filesDir
        dir.mkdirs()
        val file = File(dir, fileName).apply { writeText(content) }
        return file.absolutePath
    }

    private fun requestCameraPermission(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(activity, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            result.success(true)
            return
        }
        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(activity, arrayOf(Manifest.permission.CAMERA), CAMERA_PERMISSION_REQUEST)
    }

    /** Muss aus Activity.onRequestPermissionsResult weitergereicht werden. */
    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != CAMERA_PERMISSION_REQUEST) return false
        val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
        return true
    }

    fun attachPreview(view: PreviewView) {
        previewView = view
        bindCamera()
    }

    fun detachPreview(view: PreviewView) {
        if (previewView !== view) return
        cameraProvider?.unbindAll()
        previewView = null
        preview = null
        analysis = null
    }

    fun dispose() {
        cameraProvider?.unbindAll()
        displayManager.unregisterDisplayListener(displayListener)
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        eventSink = null
        analysisExecutor.execute { engine.close() }
        analysisExecutor.shutdown()
    }

    private fun withCameraProvider(block: (ProcessCameraProvider) -> Unit) {
        cameraProvider?.let { return block(it) }
        val future = ProcessCameraProvider.getInstance(activity)
        future.addListener({
            val provider = future.get()
            cameraProvider = provider
            block(provider)
        }, ContextCompat.getMainExecutor(activity))
    }

    private fun bindCamera() = withCameraProvider { provider ->
        val view = previewView ?: return@withCameraProvider
        val isFront = config.lensFacing == "front"
        val selector = if (isFront) CameraSelector.DEFAULT_FRONT_CAMERA else CameraSelector.DEFAULT_BACK_CAMERA
        if (!provider.hasCamera(selector)) {
            emit(mapOf("type" to "error", "message" to "Kamera '${config.lensFacing}' nicht verfügbar"))
            return@withCameraProvider
        }

        // Preview und Analyse nutzen beide 4:3, damit das Overlay passt. Die Vorschau
        // bleibt scharf, nur das Analysebild wird für MediaPipe verkleinert.
        val rotation = currentRotation()
        val newPreview = Preview.Builder()
            .setResolutionSelector(resolutionSelector4x3(Size(1280, 960)))
            .setTargetRotation(rotation)
            .build()
        newPreview.setSurfaceProvider(view.surfaceProvider)

        val analysisSize = when (config.resolution) {
            240 -> Size(320, 240)
            720 -> Size(960, 720)
            else -> Size(640, 480)
        }
        val newAnalysis = ImageAnalysis.Builder()
            .setResolutionSelector(resolutionSelector4x3(analysisSize))
            .setTargetRotation(rotation)
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888)
            // CameraX dreht nativ (libyuv), deutlich schneller als Drehen per Canvas.
            .setOutputImageRotationEnabled(true)
            .build()
        newAnalysis.setAnalyzer(analysisExecutor) { image -> engine.process(image, isFront) }

        provider.unbindAll()
        try {
            provider.bindToLifecycle(activity, selector, newPreview, newAnalysis)
            preview = newPreview
            analysis = newAnalysis
        } catch (e: Exception) {
            emit(mapOf("type" to "error", "message" to "Kamera konnte nicht gestartet werden: ${e.message}"))
        }
    }

    private fun resolutionSelector4x3(size: Size): ResolutionSelector {
        return ResolutionSelector.Builder()
            .setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY)
            .setResolutionStrategy(
                ResolutionStrategy(size, ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER),
            )
            .build()
    }

    @Suppress("DEPRECATION")
    private fun currentRotation(): Int =
        previewView?.display?.rotation ?: activity.windowManager.defaultDisplay?.rotation ?: Surface.ROTATION_0

    private fun emit(event: Map<String, Any?>) {
        mainHandler.post { eventSink?.success(event) }
    }
}
