package com.example.no_touch_cooking.vision

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.os.SystemClock
import androidx.camera.core.ImageProxy
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.framework.image.MPImage
import com.google.mediapipe.tasks.components.containers.NormalizedLandmark
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarkerResult
import com.google.mediapipe.tasks.vision.gesturerecognizer.GestureRecognizer
import com.google.mediapipe.tasks.vision.gesturerecognizer.GestureRecognizerResult
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarker
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarkerResult
import java.util.concurrent.atomic.AtomicInteger

/**
 * Kapselt Gesture Recognizer (Hand), Pose Landmarker und Face Landmarker.
 * [apply] und [process] müssen auf demselben (Analyse-)Thread aufgerufen werden,
 * die Result-Callbacks kommen von MediaPipe-Threads.
 */
class LandmarkerEngine(
    private val context: Context,
    private val emit: (Map<String, Any?>) -> Unit,
) {
    companion object {
        /** Falls ein Ergebnis ausbleibt, wird die Sperre nach dieser Zeit aufgehoben. */
        private const val IN_FLIGHT_TIMEOUT_MS = 1000L
        private const val STATS_INTERVAL_MS = 1000L
    }

    private var gestureRecognizer: GestureRecognizer? = null
    private var poseLandmarker: PoseLandmarker? = null
    private var faceLandmarker: FaceLandmarker? = null
    private var handKey: Any? = null
    private var poseKey: Any? = null
    private var faceKey: Any? = null

    private var schedule: List<Set<Model>> = listOf(setOf(Model.POSE))
    private var frameIndex = 0L
    private var lastTimestampMs = 0L

    // Anzahl laufender Erkennungen des zuletzt abgeschickten Bildes. Solange > 0
    // werden neue Kamerabilder verworfen, damit sich keine Warteschlange aufbaut.
    private val inFlight = AtomicInteger(0)
    @Volatile private var submittedAtMs = 0L

    // Wiederverwendete Puffer, um pro Bild keine neuen Bitmaps anzulegen.
    private var sourceBitmap: Bitmap? = null
    private var frameBitmap: Bitmap? = null
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)

    /** Frontkamera: x-Koordinaten der Ergebnisse spiegeln, damit sie zur gespiegelten Vorschau passen. */
    @Volatile private var mirrored = false

    private var statsStartMs = SystemClock.uptimeMillis()
    private var framesReceived = 0
    private var framesProcessed = 0
    private var prepNanos = 0L

    fun apply(config: VisionConfig) {
        val active = config.activeModels()

        val newHandKey = if (Model.HAND in active) listOf(config.numHands, config.hand, config.useGpu) else null
        if (newHandKey != handKey) {
            gestureRecognizer?.close()
            gestureRecognizer = newHandKey?.let { createGestureRecognizer(config) }
            handKey = newHandKey
        }
        val newPoseKey = if (Model.POSE in active) listOf(config.poseModel, config.pose, config.useGpu) else null
        if (newPoseKey != poseKey) {
            poseLandmarker?.close()
            poseLandmarker = newPoseKey?.let { createPoseLandmarker(config) }
            poseKey = newPoseKey
        }
        val newFaceKey = if (Model.FACE in active) listOf(config.face, config.useGpu) else null
        if (newFaceKey != faceKey) {
            faceLandmarker?.close()
            faceLandmarker = newFaceKey?.let { createFaceLandmarker(config) }
            faceKey = newFaceKey
        }

        schedule = config.schedule()
        frameIndex = 0
        // Ergebnisse geschlossener Modelle kommen nicht mehr an.
        inFlight.set(0)
    }

    fun process(image: ImageProxy, mirror: Boolean) {
        framesReceived++
        val now = SystemClock.uptimeMillis()
        emitStatsIfDue(now)

        if (inFlight.get() > 0 && now - submittedAtMs < IN_FLIGHT_TIMEOUT_MS) {
            image.close()
            return
        }

        val models = schedule[(frameIndex % schedule.size).toInt()].filter(::isLoaded)
        frameIndex++
        if (models.isEmpty()) {
            image.close()
            return
        }

        val prepStart = System.nanoTime()
        mirrored = mirror
        val frame = try {
            prepare(image)
        } finally {
            image.close()
        }
        val mpImage = BitmapImageBuilder(frame).build()
        prepNanos += System.nanoTime() - prepStart

        var timestampMs = now
        if (timestampMs <= lastTimestampMs) timestampMs = lastTimestampMs + 1
        lastTimestampMs = timestampMs

        inFlight.set(models.size)
        submittedAtMs = now
        framesProcessed++
        for (model in models) {
            try {
                when (model) {
                    Model.HAND -> gestureRecognizer?.recognizeAsync(mpImage, timestampMs)
                    Model.POSE -> poseLandmarker?.detectAsync(mpImage, timestampMs)
                    Model.FACE -> faceLandmarker?.detectAsync(mpImage, timestampMs)
                }
            } catch (e: Exception) {
                finishOne()
                emitError("Erkennung fehlgeschlagen: ${e.message}")
            }
        }
    }

    fun close() {
        gestureRecognizer?.close()
        poseLandmarker?.close()
        faceLandmarker?.close()
        gestureRecognizer = null
        poseLandmarker = null
        faceLandmarker = null
        handKey = null
        poseKey = null
        faceKey = null
    }

    private fun isLoaded(model: Model) = when (model) {
        Model.HAND -> gestureRecognizer != null
        Model.POSE -> poseLandmarker != null
        Model.FACE -> faceLandmarker != null
    }

    private fun finishOne() {
        inFlight.updateAndGet { if (it > 0) it - 1 else 0 }
    }

    /**
     * Dreht das Kamerabild in die Anzeigeausrichtung. Gespiegelt wird nicht das Bild
     * (teuer), sondern später die Koordinaten, siehe [mirrored].
     */
    private fun prepare(image: ImageProxy): Bitmap {
        val width = image.width
        val height = image.height
        val plane = image.planes[0]
        val source = if (plane.pixelStride == 4 && plane.rowStride == width * 4) {
            val bitmap = sourceBitmap?.takeIf { it.width == width && it.height == height }
                ?: Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also { sourceBitmap = it }
            plane.buffer.rewind()
            bitmap.copyPixelsFromBuffer(plane.buffer)
            bitmap
        } else {
            image.toBitmap()
        }

        val rotation = image.imageInfo.rotationDegrees
        if (rotation == 0) return source

        val swap = rotation % 180 != 0
        val outWidth = if (swap) height else width
        val outHeight = if (swap) width else height
        val frame = frameBitmap?.takeIf { it.width == outWidth && it.height == outHeight }
            ?: Bitmap.createBitmap(outWidth, outHeight, Bitmap.Config.ARGB_8888).also { frameBitmap = it }
        val matrix = Matrix().apply {
            postTranslate(-width / 2f, -height / 2f)
            postRotate(rotation.toFloat())
            postTranslate(outWidth / 2f, outHeight / 2f)
        }
        Canvas(frame).drawBitmap(source, matrix, paint)
        return frame
    }

    private fun baseOptions(modelPath: String, useGpu: Boolean) = BaseOptions.builder()
        .setModelAssetPath(modelPath)
        .setDelegate(if (useGpu) Delegate.GPU else Delegate.CPU)
        .build()

    private fun createGestureRecognizer(config: VisionConfig): GestureRecognizer? =
        createWithFallback("Gesture Recognizer", config.useGpu) { gpu ->
            val options = GestureRecognizer.GestureRecognizerOptions.builder()
                .setBaseOptions(baseOptions("models/gesture_recognizer.task", gpu))
                .setRunningMode(RunningMode.LIVE_STREAM)
                .setNumHands(config.numHands)
                .setMinHandDetectionConfidence(config.hand.minDetectionConfidence)
                .setMinHandPresenceConfidence(config.hand.minPresenceConfidence)
                .setMinTrackingConfidence(config.hand.minTrackingConfidence)
                .setResultListener(::onGestureResult)
                .setErrorListener { e ->
                    finishOne()
                    emitError("Hand: ${e.message}")
                }
                .build()
            GestureRecognizer.createFromOptions(context, options)
        }

    private fun createPoseLandmarker(config: VisionConfig): PoseLandmarker? =
        createWithFallback("Pose Landmarker", config.useGpu) { gpu ->
            val options = PoseLandmarker.PoseLandmarkerOptions.builder()
                .setBaseOptions(baseOptions("models/pose_landmarker_${config.poseModel}.task", gpu))
                .setRunningMode(RunningMode.LIVE_STREAM)
                .setNumPoses(1)
                .setMinPoseDetectionConfidence(config.pose.minDetectionConfidence)
                .setMinPosePresenceConfidence(config.pose.minPresenceConfidence)
                .setMinTrackingConfidence(config.pose.minTrackingConfidence)
                .setOutputSegmentationMasks(false)
                .setResultListener(::onPoseResult)
                .setErrorListener { e ->
                    finishOne()
                    emitError("Pose: ${e.message}")
                }
                .build()
            PoseLandmarker.createFromOptions(context, options)
        }

    private fun createFaceLandmarker(config: VisionConfig): FaceLandmarker? =
        createWithFallback("Face Landmarker", config.useGpu) { gpu ->
            val options = FaceLandmarker.FaceLandmarkerOptions.builder()
                .setBaseOptions(baseOptions("models/face_landmarker.task", gpu))
                .setRunningMode(RunningMode.LIVE_STREAM)
                .setNumFaces(1)
                .setMinFaceDetectionConfidence(config.face.minDetectionConfidence)
                .setMinFacePresenceConfidence(config.face.minPresenceConfidence)
                .setMinTrackingConfidence(config.face.minTrackingConfidence)
                .setOutputFaceBlendshapes(false)
                .setOutputFacialTransformationMatrixes(true)
                .setResultListener(::onFaceResult)
                .setErrorListener { e ->
                    finishOne()
                    emitError("Gesicht: ${e.message}")
                }
                .build()
            FaceLandmarker.createFromOptions(context, options)
        }

    private fun <T> createWithFallback(name: String, useGpu: Boolean, build: (Boolean) -> T): T? {
        return try {
            build(useGpu)
        } catch (e: Exception) {
            if (!useGpu) {
                emitError("$name konnte nicht geladen werden: ${e.message}")
                return null
            }
            emitError("$name: GPU nicht verfügbar, nutze CPU (${e.message})")
            try {
                build(false)
            } catch (e2: Exception) {
                emitError("$name konnte nicht geladen werden: ${e2.message}")
                null
            }
        }
    }

    private fun onGestureResult(result: GestureRecognizerResult, input: MPImage) {
        finishOne()
        val worldHands = result.worldLandmarks()
        val hands = result.landmarks().mapIndexed { index, landmarks ->
            val handedness = result.handedness().getOrNull(index)?.firstOrNull()
            val gesture = result.gestures().getOrNull(index)?.firstOrNull()
            val world = worldHands.getOrNull(index).orEmpty()
            val worldFlat = DoubleArray(world.size * 3)
            world.forEachIndexed { i, lm ->
                worldFlat[i * 3] = if (mirrored) -lm.x().toDouble() else lm.x().toDouble()
                worldFlat[i * 3 + 1] = lm.y().toDouble()
                worldFlat[i * 3 + 2] = lm.z().toDouble()
            }
            mapOf(
                // Das Bild wird ungespiegelt übergeben, MediaPipe liefert dann direkt die
                // tatsächliche Hand (auf dem Tablet geprüft).
                "handedness" to (handedness?.categoryName() ?: ""),
                "score" to (handedness?.score()?.toDouble() ?: 0.0),
                "gesture" to (gesture?.categoryName() ?: ""),
                "gestureScore" to (gesture?.score()?.toDouble() ?: 0.0),
                "landmarks" to flatten(landmarks, withVisibility = false),
                "worldLandmarks" to worldFlat,
            )
        }
        emitResult("hand", result.timestampMs(), input, "hands" to hands)
    }

    private fun onPoseResult(result: PoseLandmarkerResult, input: MPImage) {
        finishOne()
        val worldPoses = result.worldLandmarks()
        val poses = result.landmarks().mapIndexed { index, landmarks ->
            val world = worldPoses.getOrNull(index).orEmpty()
            val worldFlat = DoubleArray(world.size * 3)
            world.forEachIndexed { i, lm ->
                worldFlat[i * 3] = if (mirrored) -lm.x().toDouble() else lm.x().toDouble()
                worldFlat[i * 3 + 1] = lm.y().toDouble()
                worldFlat[i * 3 + 2] = lm.z().toDouble()
            }
            mapOf(
                "landmarks" to flatten(landmarks, withVisibility = true),
                "worldLandmarks" to worldFlat,
            )
        }
        emitResult("pose", result.timestampMs(), input, "poses" to poses)
    }

    private fun onFaceResult(result: FaceLandmarkerResult, input: MPImage) {
        finishOne()
        val matrices = result.facialTransformationMatrixes().orElse(null)
        val faces = result.faceLandmarks().mapIndexed { index, landmarks ->
            mapOf(
                "landmarks" to flatten(landmarks, withVisibility = false),
                "matrix" to matrices?.getOrNull(index)?.let { m -> DoubleArray(m.size) { m[it].toDouble() } },
            )
        }
        emitResult("face", result.timestampMs(), input, "faces" to faces)
    }

    private fun flatten(landmarks: List<NormalizedLandmark>, withVisibility: Boolean): DoubleArray {
        val stride = if (withVisibility) 4 else 3
        val flat = DoubleArray(landmarks.size * stride)
        val mirror = mirrored
        landmarks.forEachIndexed { i, lm ->
            flat[i * stride] = if (mirror) 1.0 - lm.x() else lm.x().toDouble()
            flat[i * stride + 1] = lm.y().toDouble()
            flat[i * stride + 2] = lm.z().toDouble()
            if (withVisibility) flat[i * stride + 3] = lm.visibility().orElse(0f).toDouble()
        }
        return flat
    }

    private fun emitResult(type: String, timestampMs: Long, input: MPImage, payload: Pair<String, Any?>) {
        emit(
            mapOf(
                "type" to type,
                "timestampMs" to timestampMs,
                "imageWidth" to input.width,
                "imageHeight" to input.height,
                "inferenceMs" to (SystemClock.uptimeMillis() - timestampMs).toInt(),
                payload,
            ),
        )
    }

    private fun emitStatsIfDue(now: Long) {
        val elapsed = now - statsStartMs
        if (elapsed < STATS_INTERVAL_MS) return
        emit(
            mapOf(
                "type" to "stats",
                "cameraFps" to framesReceived * 1000.0 / elapsed,
                "processedFps" to framesProcessed * 1000.0 / elapsed,
                "prepMs" to if (framesProcessed > 0) prepNanos / 1e6 / framesProcessed else 0.0,
            ),
        )
        statsStartMs = now
        framesReceived = 0
        framesProcessed = 0
        prepNanos = 0
    }

    private fun emitError(message: String) {
        emit(mapOf("type" to "error", "message" to message))
    }
}
