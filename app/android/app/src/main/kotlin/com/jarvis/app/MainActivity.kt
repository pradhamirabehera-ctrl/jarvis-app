package com.jarvis.app

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.media.AudioManager
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.MediaStore
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale

/**
 * Native bridge for Jarvis. All phone features (speech recognition, TTS,
 * torch, battery, volume, vibrate, notification, location, photo, open app,
 * key-value storage) are implemented with Android platform APIs so the app
 * needs zero third-party Flutter plugins.
 */
class MainActivity : FlutterActivity() {

    private lateinit var channel: MethodChannel
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var speechRecognizer: SpeechRecognizer? = null
    private var listenResult: MethodChannel.Result? = null
    private var speakResult: MethodChannel.Result? = null
    private var permissionResult: MethodChannel.Result? = null
    private var photoResult: MethodChannel.Result? = null
    private var photoFile: File? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    companion object {
        private const val CHANNEL = "jarvis/native"
        private const val REQ_PERMISSION = 1001
        private const val REQ_PHOTO = 1002
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        tts = TextToSpeech(this) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startListening" -> startListening(call.argument<String>("locale") ?: "hi-IN", result)
                "stopListening" -> {
                    speechRecognizer?.stopListening()
                    result.success(null)
                }
                "speak" -> speak(
                    call.argument<String>("text") ?: "",
                    call.argument<String>("lang") ?: "hi",
                    result
                )
                "stopSpeaking" -> {
                    tts?.stop()
                    result.success(null)
                }
                "torch" -> result.success(setTorch(call.argument<Boolean>("on") ?: true))
                "battery" -> result.success(batteryInfo())
                "vibrate" -> {
                    vibrate(call.argument<Int>("ms") ?: 1000)
                    result.success(null)
                }
                "notify" -> result.success(
                    showNotification(
                        call.argument<String>("title") ?: "Jarvis",
                        call.argument<String>("content") ?: ""
                    )
                )
                "getVolume" -> result.success(volumeInfo())
                "setVolume" -> {
                    setVolume(call.argument<Int>("volume") ?: 0)
                    result.success(null)
                }
                "location" -> location(result)
                "takePhoto" -> takePhoto(result)
                "openApp" -> result.success(openApp(call.argument<String>("package") ?: ""))
                "getPref" -> result.success(
                    getSharedPreferences("jarvis", Context.MODE_PRIVATE)
                        .getString(call.argument<String>("key") ?: "", null)
                )
                "setPref" -> {
                    getSharedPreferences("jarvis", Context.MODE_PRIVATE).edit()
                        .putString(
                            call.argument<String>("key") ?: "",
                            call.argument<String>("value") ?: ""
                        ).apply()
                    result.success(null)
                }
                "requestPermission" -> requestPermission(
                    call.argument<String>("permission") ?: "", result
                )
                "hasPermission" -> result.success(
                    hasPermission(call.argument<String>("permission") ?: "")
                )
                else -> result.notImplemented()
            }
        }
    }

    // ---------- Speech recognition ----------
    private fun startListening(localeTag: String, result: MethodChannel.Result) {
        if (!hasPermission(Manifest.permission.RECORD_AUDIO)) {
            result.success(null)
            return
        }
        listenResult?.success(null)
        listenResult = result
        mainHandler.post {
            speechRecognizer?.destroy()
            val recognizer = SpeechRecognizer.createSpeechRecognizer(this)
            speechRecognizer = recognizer
            recognizer.setRecognitionListener(object : RecognitionListener {
                override fun onResults(results: Bundle?) {
                    val matches = results?.getStringArrayList(
                        SpeechRecognizer.RESULTS_RECOGNITION
                    )
                    finishListening(matches?.firstOrNull())
                }

                override fun onError(error: Int) {
                    finishListening(null)
                }

                override fun onPartialResults(partialResults: Bundle?) {
                    val matches = partialResults?.getStringArrayList(
                        SpeechRecognizer.RESULTS_RECOGNITION
                    )
                    val text = matches?.firstOrNull()
                    if (!text.isNullOrEmpty()) {
                        channel.invokeMethod("partial", text)
                    }
                }

                override fun onReadyForSpeech(params: Bundle?) {}
                override fun onBeginningOfSpeech() {}
                override fun onRmsChanged(rmsdB: Float) {}
                override fun onBufferReceived(buffer: ByteArray?) {}
                override fun onEndOfSpeech() {}
                override fun onEvent(eventType: Int, params: Bundle?) {}
            })
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(
                    RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                    RecognizerIntent.LANGUAGE_MODEL_FREE_FORM
                )
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, localeTag)
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            }
            recognizer.startListening(intent)
        }
    }

    private fun finishListening(text: String?) {
        val r = listenResult
        listenResult = null
        mainHandler.post {
            speechRecognizer?.destroy()
            speechRecognizer = null
            r?.success(text)
        }
    }

    // ---------- Text to speech ----------
    private fun speak(text: String, lang: String, result: MethodChannel.Result) {
        val engine = tts
        if (engine == null || !ttsReady) {
            result.success(null)
            return
        }
        speakResult?.success(null)
        speakResult = result
        engine.language = if (lang == "hi") Locale("hi", "IN") else Locale("en", "IN")
        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {}
            override fun onDone(utteranceId: String?) = finishSpeaking()
            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) = finishSpeaking()
            override fun onError(utteranceId: String?, errorCode: Int) = finishSpeaking()
        })
        engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "jarvis-utterance")
    }

    private fun finishSpeaking() {
        val r = speakResult
        speakResult = null
        mainHandler.post { r?.success(null) }
    }

    // ---------- Torch ----------
    private fun setTorch(on: Boolean): Boolean {
        return try {
            val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
            val cameraId = manager.cameraIdList.firstOrNull { id ->
                manager.getCameraCharacteristics(id)
                    .get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
            } ?: return false
            manager.setTorchMode(cameraId, on)
            true
        } catch (e: Exception) {
            false
        }
    }

    // ---------- Battery ----------
    private fun batteryInfo(): Map<String, Any> {
        val intent = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = intent?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = intent?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
        val status = intent?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val pct = if (level >= 0 && scale > 0) level * 100 / scale else -1
        return mapOf(
            "percentage" to pct,
            "charging" to (status == BatteryManager.BATTERY_STATUS_CHARGING ||
                status == BatteryManager.BATTERY_STATUS_FULL)
        )
    }

    // ---------- Vibrate ----------
    private fun vibrate(ms: Int) {
        try {
            val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager)
                    .defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }
            vibrator?.vibrate(
                VibrationEffect.createOneShot(ms.toLong(), VibrationEffect.DEFAULT_AMPLITUDE)
            )
        } catch (e: Exception) {
            // ignore
        }
    }

    // ---------- Notification ----------
    private fun showNotification(title: String, content: String): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            !hasPermission(Manifest.permission.POST_NOTIFICATIONS)
        ) {
            return false
        }
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "jarvis", "Jarvis", NotificationManager.IMPORTANCE_DEFAULT
            )
            manager.createNotificationChannel(channel)
        }
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, "jarvis")
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val notification = builder
            .setContentTitle(title)
            .setContentText(content)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setAutoCancel(true)
            .build()
        manager.notify((System.currentTimeMillis() % 100000).toInt(), notification)
        return true
    }

    // ---------- Volume ----------
    private fun volumeInfo(): Map<String, Any> {
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        return mapOf(
            "volume" to audio.getStreamVolume(AudioManager.STREAM_MUSIC),
            "max" to audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        )
    }

    private fun setVolume(volume: Int) {
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        audio.setStreamVolume(
            AudioManager.STREAM_MUSIC, volume.coerceIn(0, max), 0
        )
    }

    // ---------- Location ----------
    private fun location(result: MethodChannel.Result) {
        if (!hasPermission(Manifest.permission.ACCESS_FINE_LOCATION) &&
            !hasPermission(Manifest.permission.ACCESS_COARSE_LOCATION)
        ) {
            result.success(null)
            return
        }
        val manager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        var best: Location? = null
        for (provider in listOf(
            LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER
        )) {
            try {
                @Suppress("MissingPermission")
                val loc = manager.getLastKnownLocation(provider)
                if (loc != null && (best == null || loc.time > best.time)) best = loc
            } catch (e: Exception) {
                // provider unavailable
            }
        }
        val freshEnough = best != null &&
            System.currentTimeMillis() - best.time < 2 * 60 * 1000
        if (freshEnough) {
            result.success(
                mapOf("latitude" to best!!.latitude, "longitude" to best.longitude)
            )
            return
        }
        // Ask for one fresh fix, with a 10 second timeout.
        var done = false
        val listener = object : LocationListener {
            override fun onLocationChanged(loc: Location) {
                if (done) return
                done = true
                try {
                    manager.removeUpdates(this)
                } catch (e: Exception) {
                }
                result.success(
                    mapOf("latitude" to loc.latitude, "longitude" to loc.longitude)
                )
            }

            @Deprecated("Deprecated in Java")
            override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {
            }

            override fun onProviderEnabled(provider: String) {}
            override fun onProviderDisabled(provider: String) {}
        }
        try {
            @Suppress("MissingPermission")
            manager.requestLocationUpdates(
                LocationManager.NETWORK_PROVIDER, 0L, 0f, listener, Looper.getMainLooper()
            )
        } catch (e: Exception) {
            // fall through to timeout / last known
        }
        mainHandler.postDelayed({
            if (!done) {
                done = true
                try {
                    manager.removeUpdates(listener)
                } catch (e: Exception) {
                }
                if (best != null) {
                    result.success(
                        mapOf(
                            "latitude" to best.latitude,
                            "longitude" to best.longitude
                        )
                    )
                } else {
                    result.success(null)
                }
            }
        }, 10000)
    }

    // ---------- Photo ----------
    private fun takePhoto(result: MethodChannel.Result) {
        photoResult?.success(null)
        photoResult = result
        val dir = getExternalFilesDir(android.os.Environment.DIRECTORY_PICTURES)
        if (dir == null) {
            result.success(null)
            photoResult = null
            return
        }
        val file = File(dir, "jarvis_photo.jpg")
        photoFile = file
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
            putExtra(MediaStore.EXTRA_OUTPUT, uri)
            addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQ_PHOTO)
        } catch (e: Exception) {
            result.success(null)
            photoResult = null
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_PHOTO) {
            val r = photoResult
            photoResult = null
            val file = photoFile
            if (resultCode == Activity.RESULT_OK && file != null &&
                file.exists() && file.length() > 0
            ) {
                r?.success(file.absolutePath)
            } else {
                r?.success(null)
            }
        }
    }

    // ---------- Open app ----------
    private fun openApp(packageName: String): Boolean {
        val intent = packageManager.getLaunchIntentForPackage(packageName) ?: return false
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    // ---------- Permissions ----------
    private fun hasPermission(permission: String): Boolean {
        return ContextCompat.checkSelfPermission(
            this, permission
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestPermission(permission: String, result: MethodChannel.Result) {
        if (hasPermission(permission)) {
            result.success(true)
            return
        }
        permissionResult?.success(false)
        permissionResult = result
        ActivityCompat.requestPermissions(this, arrayOf(permission), REQ_PERMISSION)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_PERMISSION) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            val r = permissionResult
            permissionResult = null
            r?.success(granted)
        }
    }

    override fun onDestroy() {
        speechRecognizer?.destroy()
        tts?.stop()
        tts?.shutdown()
        super.onDestroy()
    }
}
