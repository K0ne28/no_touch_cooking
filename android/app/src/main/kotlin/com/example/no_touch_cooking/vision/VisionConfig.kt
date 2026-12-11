package com.example.no_touch_cooking.vision

enum class Model { HAND, POSE, FACE }

data class DetectorSettings(
    val minDetectionConfidence: Float = 0.5f,
    val minPresenceConfidence: Float = 0.5f,
    val minTrackingConfidence: Float = 0.5f,
)

data class VisionConfig(
    /** front | back */
    val lensFacing: String = "front",
    /** Kurze Bildkante des Analysebilds in Pixeln: 240 | 480 | 720 (immer 4:3) */
    val resolution: Int = 480,
    val useGpu: Boolean = true,
    /** eco | balanced | precise */
    val mode: String = "balanced",
    /** pose | face */
    val faceSource: String = "pose",
    /** lite | full */
    val poseModel: String = "lite",
    val numHands: Int = 1,
    val hand: DetectorSettings = DetectorSettings(),
    val pose: DetectorSettings = DetectorSettings(),
    val face: DetectorSettings = DetectorSettings(),
) {
    private val useFaceLandmarker get() = faceSource == "face"

    /**
     * Welche Modelle auf welchem Kamerabild laufen. Der Zyklus wiederholt sich,
     * so teilen sich langsame Geräte die Rechenzeit zwischen den Modellen auf.
     */
    fun schedule(): List<Set<Model>> = when (mode) {
        "eco" ->
            if (useFaceLandmarker) listOf(setOf(Model.POSE), setOf(Model.POSE), setOf(Model.FACE))
            else listOf(setOf(Model.POSE))
        "precise" ->
            listOf(if (useFaceLandmarker) setOf(Model.HAND, Model.POSE, Model.FACE) else setOf(Model.HAND, Model.POSE))
        else ->
            // Parallel laufende Modelle nutzen GPU und CPU besser aus als strikter Wechsel
            // (gemessen auf Galaxy Tab S6 Lite).
            if (useFaceLandmarker) listOf(setOf(Model.HAND, Model.POSE), setOf(Model.HAND, Model.FACE))
            else listOf(setOf(Model.HAND, Model.POSE), setOf(Model.HAND))
    }

    fun activeModels(): Set<Model> = schedule().flatten().toSet()

    companion object {
        fun fromMap(map: Map<*, *>?): VisionConfig {
            if (map == null) return VisionConfig()
            val defaults = VisionConfig()
            fun int(key: String, fallback: Int) = (map[key] as? Number)?.toInt() ?: fallback
            fun float(key: String, fallback: Float) = (map[key] as? Number)?.toFloat() ?: fallback
            fun string(key: String, fallback: String) = map[key] as? String ?: fallback
            fun detector(prefix: String, fallback: DetectorSettings) = DetectorSettings(
                minDetectionConfidence = float("${prefix}MinDetection", fallback.minDetectionConfidence),
                minPresenceConfidence = float("${prefix}MinPresence", fallback.minPresenceConfidence),
                minTrackingConfidence = float("${prefix}MinTracking", fallback.minTrackingConfidence),
            )

            return VisionConfig(
                lensFacing = string("lensFacing", defaults.lensFacing),
                resolution = int("resolution", defaults.resolution),
                useGpu = string("delegate", "gpu") == "gpu",
                mode = string("mode", defaults.mode),
                faceSource = string("faceSource", defaults.faceSource),
                poseModel = string("poseModel", defaults.poseModel),
                numHands = int("numHands", defaults.numHands),
                hand = detector("hand", defaults.hand),
                pose = detector("pose", defaults.pose),
                face = detector("face", defaults.face),
            )
        }
    }
}
