package com.spirex.analyzer.spirex_analyzer

import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class MainActivity : FlutterActivity() {
    private val channelName = "com.spirex.analyzer/tts"
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var pendingSpeak: Pair<String, MethodChannel.Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        tts = TextToSpeech(this) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
            val pending = pendingSpeak
            pendingSpeak = null
            if (pending != null) {
                if (ttsReady) speakNow(pending.first, pending.second)
                else pending.second.error("TTS_INIT_FAILED", "تعذر تهيئة محرك الصوت في الهاتف.", null)
            }
        }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "speak" -> {
                    val text = call.argument<String>("text")?.trim().orEmpty()
                    if (text.isEmpty()) {
                        result.error("EMPTY_TEXT", "لا يوجد نص لقراءته.", null)
                    } else if (ttsReady) {
                        speakNow(text, result)
                    } else {
                        pendingSpeak?.second?.error("TTS_REPLACED", "استُبدل طلب النطق السابق.", null)
                        pendingSpeak = Pair(text, result)
                    }
                }
                "stop" -> {
                    pendingSpeak?.second?.success(null)
                    pendingSpeak = null
                    tts?.stop()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun speakNow(text: String, result: MethodChannel.Result) {
        val engine = tts
        if (engine == null) {
            result.error("TTS_UNAVAILABLE", "محرك الصوت المحلي غير متاح.", null)
            return
        }
        val hasArabic = text.any { it in '\u0600'..'\u06FF' }
        val locale = if (hasArabic) Locale("ar") else Locale.getDefault()
        val languageStatus = engine.setLanguage(locale)
        if (languageStatus == TextToSpeech.LANG_MISSING_DATA ||
            languageStatus == TextToSpeech.LANG_NOT_SUPPORTED) {
            result.error(
                "TTS_LANGUAGE_UNAVAILABLE",
                if (hasArabic) "حزمة الصوت العربي غير مثبتة في الهاتف." else "لغة الصوت غير مدعومة في الهاتف.",
                null,
            )
            return
        }
        val requestId = "spirex-${System.nanoTime()}"
        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) = Unit
            override fun onDone(utteranceId: String?) {
                if (utteranceId == requestId) runOnUiThread { result.success(null) }
            }
            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
                if (utteranceId == requestId) runOnUiThread {
                    result.error("TTS_SPEAK_FAILED", "تعذر تشغيل النطق المحلي.", null)
                }
            }
            override fun onError(utteranceId: String?, errorCode: Int) {
                onError(utteranceId)
            }
        })
        val status = engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, requestId)
        if (status == TextToSpeech.ERROR) {
            result.error("TTS_SPEAK_FAILED", "تعذر تشغيل النطق المحلي.", null)
        }
    }

    override fun onDestroy() {
        pendingSpeak?.second?.success(null)
        pendingSpeak = null
        tts?.stop()
        tts?.shutdown()
        tts = null
        super.onDestroy()
    }
}
