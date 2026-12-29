package com.example.no_touch_cooking.voice

import android.Manifest
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.vosk.Model
import java.io.File
import java.util.concurrent.Executors

/** Verbindet Vosk und Flutter. An Flutter gehen nur erkannte Wörter und Pegel, kein Ton. */
class SpeechController(
    private val activity: FlutterActivity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL = "no_touch_cooking/speech"
        const val EVENT_CHANNEL = "no_touch_cooking/speech/events"
        private const val MICROPHONE_PERMISSION_REQUEST = 4202
        private const val MODEL_NAME = "vosk-model-small-de-0.15"
    }

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private val mainHandler = Handler(Looper.getMainLooper())

    /** Laden, Starten und Stoppen nacheinander, ohne die Oberfläche zu blockieren. */
    private val worker = Executors.newSingleThreadExecutor()
    private var model: Model? = null
    private var session: VoskSession? = null

    private var eventSink: EventChannel.EventSink? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestMicrophonePermission" -> requestPermission(result)
            "start" -> {
                val config = ListenConfig.fromMap(call.arguments as? Map<*, *>)
                worker.execute { start(config) }
                result.success(null)
            }
            "stop" -> {
                worker.execute { stopSession() }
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

    fun dispose() {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        eventSink = null
        worker.execute {
            stopSession()
            model?.close()
            model = null
        }
        worker.shutdown()
    }

    private fun start(config: ListenConfig) {
        stopSession()
        try {
            val loaded = model ?: run {
                emit(mapOf("type" to "status", "state" to "loading"))
                Model(unpackModel().absolutePath).also { model = it }
            }
            emit(mapOf("type" to "vocabulary", "unknownWords" to VoskVocabulary.unknownWords(loaded, config.words)))
            session = VoskSession(loaded, config, ::emit).apply { start() }
        } catch (e: Throwable) {
            // Throwable: auch Ladefehler der nativen Bibliothek sollen sichtbar werden.
            emit(mapOf("type" to "error", "message" to "Spracherkennung nicht verfügbar: ${e.message}"))
        }
    }

    private fun stopSession() {
        val running = session ?: return
        running.shutdown()
        session = null
        emit(mapOf("type" to "status", "state" to "stopped"))
    }

    /** Vosk braucht Dateien, daher wird das Modell einmalig aus den Assets kopiert. */
    private fun unpackModel(): File {
        val target = File(activity.filesDir, MODEL_NAME)
        if (target.isDirectory) return target
        val partial = File(activity.filesDir, "$MODEL_NAME.part")
        partial.deleteRecursively()
        copyAsset("vosk/$MODEL_NAME", partial)
        check(partial.renameTo(target)) { "Modell konnte nicht entpackt werden" }
        return target
    }

    private fun copyAsset(path: String, target: File) {
        val children = activity.assets.list(path).orEmpty()
        if (children.isEmpty()) {
            target.parentFile?.mkdirs()
            activity.assets.open(path).use { input -> target.outputStream().use { input.copyTo(it) } }
        } else {
            children.forEach { copyAsset("$path/$it", File(target, it)) }
        }
    }

    private fun requestPermission(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(activity, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
            result.success(true)
            return
        }
        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(activity, arrayOf(Manifest.permission.RECORD_AUDIO), MICROPHONE_PERMISSION_REQUEST)
    }

    /** Muss aus Activity.onRequestPermissionsResult weitergereicht werden. */
    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != MICROPHONE_PERMISSION_REQUEST) return false
        val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
        return true
    }

    private fun emit(event: Map<String, Any?>) {
        mainHandler.post { eventSink?.success(event) }
    }
}
