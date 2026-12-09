package com.example.surfeye2

import android.content.ContentValues
import android.content.pm.ActivityInfo
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.view.OrientationEventListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Screen rotation for a phone that may be mounted upside down on the rig.
 *
 * `sensorPortrait` alone is not enough: Android only follows a 180° sensor
 * reading for it when the device enables `config_allowAllRotations`, which
 * most phones do not. An explicit REVERSE_PORTRAIT request is always honoured,
 * so the app follows the sensor itself in "auto" and can be locked either way
 * up from the home screen ("surfeye/orientation" channel).
 *
 * "surfeye/gallery" saves an exported measurement photo into the phone's
 * Pictures/SurfEye album.
 */
class MainActivity : FlutterActivity() {
    private var mode = "auto"
    private var listener: OrientationEventListener? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "surfeye/orientation")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setMode" -> {
                        applyMode(call.arguments as? String ?: "auto")
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "surfeye/gallery")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveImage") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.argument<ByteArray>("bytes")
                val name = call.argument<String>("name") ?: "SurfEye.png"
                if (bytes == null) {
                    result.error("args", "no image", null)
                    return@setMethodCallHandler
                }
                Thread {
                    val saved = try {
                        saveToPictures(bytes, name)
                    } catch (e: Exception) {
                        null
                    }
                    runOnUiThread {
                        if (saved != null) result.success(saved) else result.error("io", "save failed", null)
                    }
                }.start()
            }
    }

    /** Writes a PNG into Pictures/SurfEye; returns where it went. */
    private fun saveToPictures(bytes: ByteArray, name: String): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, name)
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/SurfEye")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("insert failed")
            contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("no stream")
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            return "Pictures/SurfEye/$name"
        }
        // Android 9 and older: the app's own Pictures folder needs no
        // permission; the media scan makes it show up in the gallery
        val dir = java.io.File(getExternalFilesDir(Environment.DIRECTORY_PICTURES), "SurfEye")
        dir.mkdirs()
        val file = java.io.File(dir, name)
        file.writeBytes(bytes)
        MediaScannerConnection.scanFile(this, arrayOf(file.absolutePath), arrayOf("image/png"), null)
        return file.absolutePath
    }

    private fun applyMode(m: String) {
        mode = m
        when (m) {
            "upright" -> {
                listener?.disable()
                requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
            }
            "upsideDown" -> {
                listener?.disable()
                requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_REVERSE_PORTRAIT
            }
            else -> {
                if (requestedOrientation != ActivityInfo.SCREEN_ORIENTATION_REVERSE_PORTRAIT) {
                    requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
                }
                startListening()
            }
        }
    }

    /** The system rotation lock: when it is on, "auto" stays put. */
    private fun autoRotateAllowed(): Boolean =
        Settings.System.getInt(contentResolver, Settings.System.ACCELEROMETER_ROTATION, 0) == 1

    private fun startListening() {
        val l = listener ?: object : OrientationEventListener(this) {
            override fun onOrientationChanged(degrees: Int) {
                if (degrees == ORIENTATION_UNKNOWN || mode != "auto") return
                if (!autoRotateAllowed()) return
                // wide dead zones in between, so a tilted phone does not flicker
                val target = when {
                    degrees in 150..210 -> ActivityInfo.SCREEN_ORIENTATION_REVERSE_PORTRAIT
                    degrees <= 30 || degrees >= 330 -> ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
                    else -> return
                }
                if (requestedOrientation != target) requestedOrientation = target
            }
        }.also { listener = it }
        if (l.canDetectOrientation()) l.enable()
    }

    override fun onResume() {
        super.onResume()
        if (mode == "auto") listener?.let { if (it.canDetectOrientation()) it.enable() }
    }

    override fun onPause() {
        listener?.disable()
        super.onPause()
    }

    override fun onDestroy() {
        listener?.disable()
        listener = null
        super.onDestroy()
    }
}
