package com.example.no_touch_cooking.voice

import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.audiofx.NoiseSuppressor
import com.sun.jna.Native
import com.sun.jna.Pointer
import org.json.JSONArray
import org.json.JSONObject
import org.vosk.LibVosk
import org.vosk.Model
import org.vosk.Recognizer
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.sqrt

/** Einstellungen, die eine laufende Aufnahme betreffen. */
data class ListenConfig(
    val words: List<String>,
    /** Zusätzliche Wörter in der Grammatik, die fremde Wörter abfangen sollen. */
    val decoys: List<String>,
    val pauseMs: Int,
    val noiseSuppression: Boolean,
) {
    val grammar: String get() = JSONArray((words + decoys).distinct() + "[unk]").toString()

    companion object {
        fun fromMap(map: Map<*, *>?): ListenConfig {
            fun strings(key: String) = (map?.get(key) as? List<*>)?.filterIsInstance<String>() ?: emptyList()
            return ListenConfig(
                words = strings("words"),
                decoys = strings("decoys"),
                pauseMs = (map?.get("pauseMs") as? Number)?.toInt() ?: 500,
                noiseSuppression = map?.get("noiseSuppression") as? Boolean ?: false,
            )
        }
    }
}

/** Die Java-Bibliothek bietet die Vokabularprüfung von libvosk nicht an. */
object VoskVocabulary {
    init {
        LibVosk.setLogLevel(org.vosk.LogLevel.WARNINGS)
        Native.register(VoskVocabulary::class.java, "vosk")
    }

    @JvmStatic
    private external fun vosk_model_find_word(model: Pointer, word: String): Int

    /** Wörter aus [phrases], die das Modell nicht kennt und daher nie erkennt. */
    fun unknownWords(model: Model, phrases: List<String>): List<String> =
        phrases.flatMap { it.split(' ') }.distinct().filter { vosk_model_find_word(model.pointer, it) < 0 }
}

/**
 * Nimmt vom Mikrofon auf und erkennt die Wörter der Grammatik. Aufnahme und
 * Erkennung laufen in diesem Thread, es wird nichts gespeichert.
 */
class VoskSession(
    private val model: Model,
    private val config: ListenConfig,
    private val emit: (Map<String, Any?>) -> Unit,
) : Thread("vosk") {
    private companion object {
        const val SAMPLE_RATE = 16000
        const val CHUNK = SAMPLE_RATE / 10
        const val MAX_UTTERANCE_SECONDS = 8f
        const val SILENCE_TIMEOUT_SECONDS = 5f
        const val LEVEL_HISTORY_CHUNKS = 200
    }

    @Volatile
    private var running = true

    /** Lautstärke je Block: Position des letzten Samples und Pegel in dBFS. */
    private val levels = ArrayDeque<Pair<Long, Double>>()
    private var totalSamples = 0L

    fun shutdown() {
        running = false
        join(2000)
    }

    override fun run() {
        try {
            listen()
        } catch (e: Exception) {
            emit(mapOf("type" to "error", "message" to "Spracherkennung abgebrochen: ${e.message}"))
        }
    }

    @SuppressLint("MissingPermission")
    private fun listen() {
        val minBuffer = AudioRecord.getMinBufferSize(SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val record = AudioRecord(
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
            max(minBuffer, SAMPLE_RATE * 2),
        )
        var suppressor: NoiseSuppressor? = null
        try {
            check(record.state == AudioRecord.STATE_INITIALIZED) { "Mikrofon nicht verfügbar" }
            val suppressorAvailable = NoiseSuppressor.isAvailable()
            if (suppressorAvailable) {
                suppressor = NoiseSuppressor.create(record.audioSessionId)?.apply { enabled = config.noiseSuppression }
            }
            Recognizer(model, SAMPLE_RATE.toFloat(), config.grammar).use { recognizer ->
                recognizer.setWords(true)
                recognizer.setEndpointerDelays(SILENCE_TIMEOUT_SECONDS, config.pauseMs / 1000f, MAX_UTTERANCE_SECONDS)
                record.startRecording()
                check(record.recordingState == AudioRecord.RECORDSTATE_RECORDING) { "Mikrofon wird bereits benutzt" }
                emit(mapOf("type" to "status", "state" to "listening", "noiseSuppressorAvailable" to suppressorAvailable))
                recognize(record, recognizer)
            }
        } finally {
            suppressor?.release()
            record.release()
        }
    }

    private fun recognize(record: AudioRecord, recognizer: Recognizer) {
        val buffer = ShortArray(CHUNK)
        var lastPartial = ""
        while (running) {
            val count = record.read(buffer, 0, buffer.size)
            check(count >= 0) { "Mikrofon-Lesefehler $count" }
            if (count == 0) continue
            totalSamples += count
            val level = levelDb(buffer, count)
            levels.addLast(totalSamples to level)
            if (levels.size > LEVEL_HISTORY_CHUNKS) levels.removeFirst()
            emit(mapOf("type" to "level", "db" to level))

            if (recognizer.acceptWaveForm(buffer, count)) {
                emitResult(recognizer.result)
                lastPartial = ""
            } else {
                val partial = JSONObject(recognizer.partialResult).optString("partial")
                if (partial != lastPartial) {
                    lastPartial = partial
                    emit(mapOf("type" to "partial", "text" to partial))
                }
            }
        }
    }

    private fun emitResult(json: String) {
        val result = JSONObject(json)
        val words = result.optJSONArray("result") ?: return
        val now = totalSamples.toDouble() / SAMPLE_RATE
        emit(
            mapOf(
                "type" to "result",
                "text" to result.optString("text"),
                "words" to List(words.length()) { i ->
                    val word = words.getJSONObject(i)
                    // Vosk zählt die Zeiten in Sekunden seit Aufnahmebeginn.
                    val start = word.getDouble("start")
                    val end = word.getDouble("end")
                    mapOf(
                        "word" to word.getString("word"),
                        "confidence" to word.getDouble("conf"),
                        "startAgoMs" to ((now - start) * 1000).toInt(),
                        "levelDb" to peakLevel(start, end),
                    )
                },
            ),
        )
    }

    /** Lautester Block, der in die Zeit des Worts fällt. */
    private fun peakLevel(startSeconds: Double, endSeconds: Double): Double {
        val from = startSeconds * SAMPLE_RATE
        val to = endSeconds * SAMPLE_RATE
        return levels.filter { (last, _) -> last > from && last - CHUNK < to }.maxOfOrNull { it.second }
            ?: levels.lastOrNull()?.second
            ?: -90.0
    }

    private fun levelDb(buffer: ShortArray, count: Int): Double {
        var sum = 0.0
        for (i in 0 until count) {
            val sample = buffer[i] / 32768.0
            sum += sample * sample
        }
        return max(-90.0, 20 * log10(sqrt(sum / count) + 1e-9))
    }
}
