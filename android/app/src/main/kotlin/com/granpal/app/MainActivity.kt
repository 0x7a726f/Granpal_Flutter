package com.granpal.app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class MainActivity : FlutterActivity() {
    private var ttsChannel: MethodChannel? = null
    private var textToSpeech: TextToSpeech? = null
    private var ttsReady = false
    private var ttsInitializing = false
    private var pendingUtteranceId: String? = null
    private var pendingText: String? = null
    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "granpal/phone")
            .setMethodCallHandler { call, result ->
                if (call.method != "dial") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val number = call.arguments as? String
                if (number.isNullOrBlank()) {
                    result.success(false)
                    return@setMethodCallHandler
                }

                try {
                    startActivity(Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", number, null)))
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "granpal/maps")
            .setMethodCallHandler { call, result ->
                if (call.method != "directions") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val uri = (call.arguments as? String)?.let { Uri.parse(it) }
                if (uri == null || uri.scheme != "https" ||
                    uri.host != "www.google.com" || uri.path != "/maps/dir/"
                ) {
                    result.success(false)
                    return@setMethodCallHandler
                }

                val mapsIntent = Intent(Intent.ACTION_VIEW, uri)
                    .setPackage("com.google.android.apps.maps")
                try {
                    startActivity(mapsIntent)
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    try {
                        startActivity(Intent(Intent.ACTION_VIEW, uri))
                        result.success(true)
                    } catch (_: ActivityNotFoundException) {
                        result.success(false)
                    }
                }
            }
        // Opens only OpenStreetMap's copyright page (the map credit's link).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "granpal/links")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val uri = (call.arguments as? String)?.let { Uri.parse(it) }
                if (uri == null || uri.scheme != "https" ||
                    uri.host != "www.openstreetmap.org" || uri.path != "/copyright"
                ) {
                    result.success(false)
                    return@setMethodCallHandler
                }

                try {
                    startActivity(Intent(Intent.ACTION_VIEW, uri))
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
        // Speaks English prompts aloud through Android's built-in TextToSpeech engine.
        ttsChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "granpal/tts").also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "speak" -> {
                        val args = call.arguments as? Map<*, *>
                        val id = args?.get("id") as? String
                        val text = args?.get("text") as? String
                        if (id.isNullOrBlank() || text.isNullOrBlank()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        speakText(id, text, result)
                    }
                    "stop" -> {
                        clearPendingUtterance()
                        textToSpeech?.stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun speakText(id: String, text: String, result: MethodChannel.Result) {
        val engine = textToSpeech
        if (ttsReady && engine != null) {
            val status = engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, id)
            result.success(status == TextToSpeech.SUCCESS)
            return
        }

        clearPendingUtterance()
        pendingUtteranceId = id
        pendingText = text
        pendingResult = result

        if (ttsInitializing) return
        ttsInitializing = true
        try {
            textToSpeech = TextToSpeech(applicationContext) { status ->
                runOnUiThread { onTtsInitialized(status) }
            }
        } catch (_: Exception) {
            ttsInitializing = false
            clearPendingUtterance()
        }
    }

    private fun onTtsInitialized(status: Int) {
        ttsInitializing = false
        val engine = textToSpeech
        if (isDestroyed || engine == null || status != TextToSpeech.SUCCESS) {
            ttsReady = false
            engine?.shutdown()
            textToSpeech = null
            clearPendingUtterance()
            return
        }

        val usStatus = engine.setLanguage(Locale.US)
        if (usStatus == TextToSpeech.LANG_MISSING_DATA ||
            usStatus == TextToSpeech.LANG_NOT_SUPPORTED
        ) {
            engine.setLanguage(Locale.ENGLISH)
        }
        engine.setSpeechRate(0.95f)
        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {}

            override fun onDone(utteranceId: String?) {
                notifyTtsComplete(utteranceId)
            }

            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
                notifyTtsComplete(utteranceId)
            }

            override fun onError(utteranceId: String?, errorCode: Int) {
                notifyTtsComplete(utteranceId)
            }

            override fun onStop(utteranceId: String?, interrupted: Boolean) {
                notifyTtsComplete(utteranceId)
            }
        })

        ttsReady = true
        val queuedId = pendingUtteranceId
        val queuedText = pendingText
        val queuedResult = pendingResult
        pendingUtteranceId = null
        pendingText = null
        pendingResult = null
        if (queuedId != null && queuedText != null && queuedResult != null) {
            val speakStatus = engine.speak(queuedText, TextToSpeech.QUEUE_FLUSH, null, queuedId)
            queuedResult.success(speakStatus == TextToSpeech.SUCCESS)
        }
    }

    private fun notifyTtsComplete(utteranceId: String?) {
        if (utteranceId == null) return
        runOnUiThread {
            ttsChannel?.invokeMethod("onComplete", utteranceId)
        }
    }

    private fun clearPendingUtterance() {
        pendingResult?.success(false)
        pendingResult = null
        pendingUtteranceId = null
        pendingText = null
    }

    override fun onDestroy() {
        clearPendingUtterance()
        ttsReady = false
        ttsInitializing = false
        textToSpeech?.stop()
        textToSpeech?.shutdown()
        textToSpeech = null
        ttsChannel?.setMethodCallHandler(null)
        ttsChannel = null
        super.onDestroy()
    }
}
