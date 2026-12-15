package com.granpal.app

import android.Manifest
import android.annotation.SuppressLint
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Address
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Looper
import android.os.SystemClock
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
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.sqrt

class MainActivity : FlutterActivity() {
    private var ttsChannel: MethodChannel? = null
    private var vibrationChannel: MethodChannel? = null
    private var locationChannel: MethodChannel? = null
    private var locationListener: LocationListener? = null
    private var accelerometerChannel: MethodChannel? = null
    private var accelerometerListener: SensorEventListener? = null
    @Volatile
    private var lastAccelerometerSentMs = 0L
    private var pendingLocationPermissionResult: MethodChannel.Result? = null
    private var geocodeExecutor: ExecutorService? = null
    private var geocodeGeneration = 0
    private var lastRequestedLat: Double? = null
    private var lastRequestedLon: Double? = null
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
        // Reads GPS location through Android's LocationManager and labels places with Geocoder.
        locationChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "granpal/location",
        ).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val args = call.arguments as? Map<*, *>
                        val requestPermission = args?.get("requestPermission") as? Boolean ?: false
                        startLocationUpdates(requestPermission, result)
                    }
                    "stop" -> {
                        stopLocationUpdates()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Streams accelerometer samples for on-device fall detection in elder mode.
        accelerometerChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "granpal/accelerometer",
        ).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> result.success(startAccelerometer())
                    "stop" -> {
                        stopAccelerometer()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun startAccelerometer(): Boolean {
        if (accelerometerListener != null) return true
        val manager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
            ?: return false
        val sensor = manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
            ?: return false
        lastAccelerometerSentMs = 0L

        val listener = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent?) {
                if (event == null || event.values.size < 3) return
                val x = event.values[0].toDouble()
                val y = event.values[1].toDouble()
                val z = event.values[2].toDouble()
                if (!x.isFinite() || !y.isFinite() || !z.isFinite()) return

                val tsMs = SystemClock.elapsedRealtime()
                val magnitude = sqrt(x * x + y * y + z * z)
                val isSpike = magnitude >= ACCELEROMETER_SPIKE_THRESHOLD
                val prevSentMs = lastAccelerometerSentMs
                if (!isSpike &&
                    prevSentMs > 0L &&
                    tsMs - prevSentMs < ACCELEROMETER_THROTTLE_MS
                ) {
                    return
                }
                lastAccelerometerSentMs = tsMs
                if (isSpike) {
                    Log.d(
                        ACCELEROMETER_TAG,
                        String.format(
                            Locale.US,
                            "spike mag=%.2f (x=%.2f, y=%.2f, z=%.2f) ts=%d",
                            magnitude,
                            x,
                            y,
                            z,
                            tsMs,
                        ),
                    )
                }

                val self = this
                runOnUiThread {
                    if (isDestroyed || accelerometerListener !== self) return@runOnUiThread
                    accelerometerChannel?.invokeMethod(
                        "onSample",
                        mapOf(
                            "x" to x,
                            "y" to y,
                            "z" to z,
                            "timestampMs" to tsMs,
                        ),
                    )
                }
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }

        accelerometerListener = listener
        val registered = try {
            manager.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_GAME)
        } catch (_: Exception) {
            false
        }
        if (!registered) {
            accelerometerListener = null
            Log.d(ACCELEROMETER_TAG, "failed to register accelerometer listener")
            return false
        }

        Log.d(ACCELEROMETER_TAG, "registered accelerometer listener (${sensor.name})")
        return true
    }

    private fun stopAccelerometer() {
        lastAccelerometerSentMs = 0L
        val listener = accelerometerListener ?: return
        accelerometerListener = null
        val manager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        try {
            manager?.unregisterListener(listener)
        } catch (_: Exception) {
            // Safe no-op if sensor manager is unavailable.
        }
        Log.d(ACCELEROMETER_TAG, "unregistered accelerometer listener")
    }

    private fun hasLocationPermission(): Boolean =
        checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED ||
            checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

    private fun startLocationUpdates(
        requestPermission: Boolean,
        result: MethodChannel.Result,
    ) {
        if (hasLocationPermission()) {
            result.success(registerLocationProviders())
            return
        }
        if (!requestPermission) {
            result.success(false)
            return
        }
        pendingLocationPermissionResult?.success(false)
        pendingLocationPermissionResult = result
        requestPermissions(
            arrayOf(
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.ACCESS_COARSE_LOCATION,
            ),
            LOCATION_PERMISSION_REQUEST_CODE,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (requestCode == LOCATION_PERMISSION_REQUEST_CODE) {
            val callback = pendingLocationPermissionResult
            pendingLocationPermissionResult = null
            val granted = grantResults.any { it == PackageManager.PERMISSION_GRANTED } ||
                hasLocationPermission()
            if (granted) {
                val started = if (!isDestroyed) registerLocationProviders() else false
                callback?.success(started)
            } else {
                Log.d(LOCATION_TAG, "location permission denied")
                callback?.success(false)
            }
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    @SuppressLint("MissingPermission")
    private fun registerLocationProviders(): Boolean {
        if (!hasLocationPermission()) return false
        val manager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
            ?: return false
        if (locationListener != null) return true

        val listener = LocationListener { location ->
            handleLocationFix(location)
        }

        val providers = buildList {
            add(LocationManager.GPS_PROVIDER)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                add(LocationManager.FUSED_PROVIDER)
            }
            add(LocationManager.NETWORK_PROVIDER)
        }

        var registeredAny = false
        for (provider in providers) {
            try {
                if (manager.allProviders.contains(provider)) {
                    manager.requestLocationUpdates(
                        provider,
                        LOCATION_MIN_TIME_MS,
                        LOCATION_MIN_DISTANCE_M,
                        listener,
                        Looper.getMainLooper(),
                    )
                    registeredAny = true
                }
            } catch (_: SecurityException) {
                // Permission revoked mid-call.
            } catch (_: IllegalArgumentException) {
                // Provider unavailable on this image.
            }
        }

        if (!registeredAny) return false
        locationListener = listener
        Log.d(LOCATION_TAG, "started location updates")

        // Emit the most recent existing fix if one is already available on the device.
        val bestLast = providers
            .mapNotNull { provider ->
                try {
                    manager.getLastKnownLocation(provider)
                } catch (_: Exception) {
                    null
                }
            }
            .maxByOrNull { it.time }
        if (bestLast != null) {
            handleLocationFix(bestLast)
        }
        return true
    }

    private fun stopLocationUpdates() {
        geocodeGeneration++
        lastRequestedLat = null
        lastRequestedLon = null
        val listener = locationListener ?: return
        locationListener = null
        val manager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        try {
            manager?.removeUpdates(listener)
        } catch (_: SecurityException) {
            // Safe no-op if permission was revoked.
        }
        Log.d(LOCATION_TAG, "stopped location updates")
    }

    private fun handleLocationFix(location: Location) {
        val lat = location.latitude
        val lon = location.longitude
        if (!lat.isFinite() || !lon.isFinite()) return
        if (lastRequestedLat == lat && lastRequestedLon == lon) return
        lastRequestedLat = lat
        lastRequestedLon = lon
        val generation = ++geocodeGeneration
        val fallbackLabel = String.format(Locale.US, "%.4f, %.4f", lat, lon)
        Log.d(LOCATION_TAG, "fix lat=$lat lon=$lon")

        if (!Geocoder.isPresent()) {
            deliverLocationFix(generation, lat, lon, fallbackLabel)
            return
        }

        val geocoder = Geocoder(applicationContext, Locale.ENGLISH)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            try {
                geocoder.getFromLocation(
                    lat,
                    lon,
                    1,
                    object : Geocoder.GeocodeListener {
                        override fun onGeocode(addresses: MutableList<Address>) {
                            val label = formatAddressLabel(addresses.firstOrNull()) ?: fallbackLabel
                            deliverLocationFix(generation, lat, lon, label)
                        }

                        override fun onError(errorMessage: String?) {
                            deliverLocationFix(generation, lat, lon, fallbackLabel)
                        }
                    },
                )
            } catch (_: Exception) {
                deliverLocationFix(generation, lat, lon, fallbackLabel)
            }
        } else {
            val executor = geocodeExecutor ?: Executors.newSingleThreadExecutor().also {
                geocodeExecutor = it
            }
            executor.execute {
                val label = try {
                    @Suppress("DEPRECATION")
                    val addresses = geocoder.getFromLocation(lat, lon, 1)
                    formatAddressLabel(addresses?.firstOrNull()) ?: fallbackLabel
                } catch (_: Exception) {
                    fallbackLabel
                }
                deliverLocationFix(generation, lat, lon, label)
            }
        }
    }

    private fun deliverLocationFix(
        generation: Int,
        lat: Double,
        lon: Double,
        label: String,
    ) {
        runOnUiThread {
            if (isDestroyed || locationListener == null || generation != geocodeGeneration) {
                return@runOnUiThread
            }
            locationChannel?.invokeMethod(
                "onLocation",
                mapOf(
                    "latitude" to lat,
                    "longitude" to lon,
                    "label" to label,
                ),
            )
        }
    }

    private fun formatAddressLabel(address: Address?): String? {
        if (address == null) return null
        val parts = linkedSetOf<String>()
        val primary = listOfNotNull(
            address.thoroughfare?.trim(),
            address.subLocality?.trim(),
            address.featureName?.trim()?.takeUnless { it.all { ch -> ch.isDigit() || ch == '-' } },
        ).firstOrNull { it.isNotEmpty() }
        val secondary = listOfNotNull(
            address.locality?.trim(),
            address.adminArea?.trim(),
            address.countryName?.trim(),
        ).firstOrNull { it.isNotEmpty() }
        if (primary != null) parts.add(primary)
        if (secondary != null) parts.add(secondary)
        if (parts.isNotEmpty()) return parts.joinToString(", ")
        return address.getAddressLine(0)?.trim()?.takeIf { it.isNotEmpty() }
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
            // Stronger, longer max-amplitude bursts across the red last 5 seconds of E2 (~4.8 s).
            "fallCheckUrgent" -> VibrationSpec(
                timings = longArrayOf(0, 650, 200, 650, 200, 650, 200, 650, 200, 650, 200, 550),
                amplitudes = intArrayOf(0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255),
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
        pendingLocationPermissionResult?.success(false)
        pendingLocationPermissionResult = null
        stopLocationUpdates()
        geocodeExecutor?.shutdownNow()
        geocodeExecutor = null
        locationChannel?.setMethodCallHandler(null)
        locationChannel = null
        stopAccelerometer()
        accelerometerChannel?.setMethodCallHandler(null)
        accelerometerChannel = null
        super.onDestroy()
    }

    private class VibrationSpec(
        val timings: LongArray,
        val amplitudes: IntArray,
        val urgent: Boolean,
    )

    companion object {
        private const val VIBRATION_TAG = "GranPalVibration"
        private const val LOCATION_TAG = "GranPalLocation"
        private const val ACCELEROMETER_TAG = "GranPalAccelerometer"
        private const val ACCELEROMETER_THROTTLE_MS = 45L
        private const val ACCELEROMETER_SPIKE_THRESHOLD = 18.0
        private const val LOCATION_PERMISSION_REQUEST_CODE = 1003
        private const val LOCATION_MIN_TIME_MS = 5000L
        private const val LOCATION_MIN_DISTANCE_M = 10f
    }
}
