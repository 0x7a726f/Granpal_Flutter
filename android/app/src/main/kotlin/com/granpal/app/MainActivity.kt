package com.granpal.app

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class MainActivity : FlutterActivity() {
    private var ttsChannel: MethodChannel? = null
    private var vibrationChannel: MethodChannel? = null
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
        // Distinct tactile alerts through Android's Vibrator / VibrationEffect APIs.
        vibrationChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "granpal/vibration",
        ).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "vibrate" -> {
                        val pattern = call.arguments as? String
                        if (pattern.isNullOrBlank()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        result.success(vibratePattern(pattern))
                    }
                    "cancel" -> {
                        Log.d(VIBRATION_TAG, "cancel")
                        getSystemVibrator()?.cancel()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun getSystemVibrator(): Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)
                ?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }

    private fun vibratePattern(pattern: String): Boolean {
        val spec = when (pattern) {
            // Three brisk pulses when E2 fall safety check opens.
            "fallCheck" -> VibrationSpec(
                timings = longArrayOf(0, 260, 140, 260, 140, 260),
                amplitudes = intArrayOf(0, 200, 0, 200, 0, 200),
                urgent = true,
            )
            // Stronger, longer max-amplitude bursts for the red last 5 seconds of E2.
            "fallCheckUrgent" -> VibrationSpec(
                timings = longArrayOf(0, 450, 120, 450, 120, 450, 120, 450),
                amplitudes = intArrayOf(0, 255, 0, 255, 0, 255, 0, 255),
                urgent = true,
            )
            // Two gentle pulses when E4 medication reminder opens.
            "medicationReminder" -> VibrationSpec(
                timings = longArrayOf(0, 160, 140, 160),
                amplitudes = intArrayOf(0, 140, 0, 140),
                urgent = false,
            )
            // Rising tactile pulses during the 2-second SOS button hold on E1.
            "sosHold" -> VibrationSpec(
                timings = longArrayOf(0, 80, 220, 120, 220, 160, 220, 220, 180, 320),
                amplitudes = intArrayOf(0, 120, 0, 155, 0, 190, 0, 225, 0, 255),
                urgent = true,
            )
            else -> return false
        }

        Log.d(VIBRATION_TAG, "vibrate pattern=$pattern")
        val vibrator = getSystemVibrator() ?: return false
        if (!vibrator.hasVibrator()) return false

        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val effect = if (vibrator.hasAmplitudeControl()) {
                    VibrationEffect.createWaveform(spec.timings, spec.amplitudes, -1)
                } else {
                    VibrationEffect.createWaveform(spec.timings, -1)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    val usage = if (spec.urgent) {
                        VibrationAttributes.USAGE_ALARM
                    } else {
                        VibrationAttributes.USAGE_NOTIFICATION
                    }
                    val attrs = VibrationAttributes.Builder().setUsage(usage).build()
                    vibrator.vibrate(effect, attrs)
                } else {
                    vibrator.vibrate(effect)
                }
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(spec.timings, -1)
            }
            true
        } catch (_: Exception) {
            false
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
        getSystemVibrator()?.cancel()
        vibrationChannel?.setMethodCallHandler(null)
        vibrationChannel = null
        super.onDestroy()
    }

    private class VibrationSpec(
        val timings: LongArray,
        val amplitudes: IntArray,
        val urgent: Boolean,
    )

    companion object {
        private const val VIBRATION_TAG = "GranPalVibration"
    }
}
