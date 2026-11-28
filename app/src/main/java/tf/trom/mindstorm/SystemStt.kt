package tf.trom.mindstorm

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer

/**
 * Recunoscătorul vocal al telefonului, pornit în buclă (se repornește după fiecare frază), preferând
 * varianta pe dispozitiv. Se rulează pe firul principal. Limba se cere ca etichetă BCP-47; ce nu știe
 * telefonul nu poate fi transcris — pentru acele limbi există notele tastate sau modelul importat.
 */
class SystemStt(
    private val ctx: Context,
    private val lang: String,
    private val onPartial: (String) -> Unit,
    private val onFinal: (String) -> Unit,
    private val onFatal: (String) -> Unit,
) {
    private val main = Handler(Looper.getMainLooper())
    private var sr: SpeechRecognizer? = null
    private var active = false
    private var failures = 0

    fun start(): Boolean {
        if (!SpeechRecognizer.isRecognitionAvailable(ctx)) return false
        active = true
        main.post { create(); listen() }
        return true
    }

    fun stop() {
        active = false
        main.removeCallbacksAndMessages(null)
        runCatching { sr?.cancel() }
        runCatching { sr?.destroy() }
        sr = null
    }

    private fun create() {
        sr = if (Build.VERSION.SDK_INT >= 33 && SpeechRecognizer.isOnDeviceRecognitionAvailable(ctx)) {
            SpeechRecognizer.createOnDeviceSpeechRecognizer(ctx)
        } else {
            SpeechRecognizer.createSpeechRecognizer(ctx)
        }
        sr?.setRecognitionListener(listener)
    }

    private fun listen() {
        if (!active) return
        val tag = when (lang) {
            "en" -> "en-US"
            "pt" -> "pt-PT"
            "ro" -> "ro-RO"
            "sr" -> "sr-RS"
            "el" -> "el-GR"
            "hy" -> "hy-AM"
            "sq" -> "sq-AL"
            "mk" -> "mk-MK"
            "uk" -> "uk-UA"
            // fără recunoaștere proprie: cea mai apropiată limbă (aproximativ)
            "crh" -> "tr-TR"
            "rue" -> "uk-UA"
            "rmy" -> "ro-RO"
            else -> lang
        }
        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, tag)
            .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 2000L)
            .putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, ctx.packageName)
        runCatching { sr?.startListening(i) }.onFailure { retry(1000) }
    }

    private fun retry(delayMs: Long) {
        if (!active) return
        main.postDelayed({ listen() }, delayMs)
    }

    private val listener = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}
        override fun onEvent(eventType: Int, params: Bundle?) {}

        override fun onPartialResults(partialResults: Bundle?) {
            val t = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
            if (!t.isNullOrBlank()) onPartial(t)
        }

        override fun onResults(results: Bundle?) {
            failures = 0
            val t = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
            if (!t.isNullOrBlank()) onFinal(t.trim())
            retry(150)
        }

        override fun onError(error: Int) {
            when (error) {
                SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> retry(150)
                SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> {
                    active = false
                    onFatal("err_no_perm")
                }
                SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED, SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> {
                    active = false
                    onFatal("err_system_lang")
                }
                else -> {
                    // ocupat, rețea, client: câteva reîncercări, apoi renunțăm
                    if (++failures > 8) {
                        active = false
                        onFatal("err_system")
                    } else {
                        runCatching { sr?.cancel() }
                        retry(600L * failures)
                    }
                }
            }
        }
    }
}
