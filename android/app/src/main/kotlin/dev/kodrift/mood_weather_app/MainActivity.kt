package dev.kodrift.mood_weather_app

import android.app.WallpaperManager
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

// FlutterFragmentActivity (not plain FlutterActivity): the
// local_auth biometric prompt requires a FragmentActivity —
// with a plain Activity its authenticate() throws
// notFragmentActivity, so App Lock (v1.6.0) could never turn on
// or unlock on Android. Fixed in v1.11.0.
class MainActivity : FlutterFragmentActivity() {

    // Wallpaper Sync (v1.10.0): decode + set run on this single
    // background thread, never the UI thread, so a mood tap
    // never janks. Single-threaded also serialises rapid calls.
    private val wallpaperExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.kodrift.mood_weather_app/wallpaper"
        ).setMethodCallHandler { call, result ->
            if (call.method != "setWallpaper") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("bytes")
            val target = call.argument<String>("target") ?: "both"
            if (bytes == null || bytes.isEmpty()) {
                Log.e(TAG, "setWallpaper called with no artwork bytes")
                result.success(mapOf("outcome" to "decode_failed"))
                return@setMethodCallHandler
            }
            try {
                wallpaperExecutor.execute {
                    val outcome = try {
                        setWallpaper(bytes, target)
                    } catch (e: Exception) {
                        Log.e(TAG, "Wallpaper set failed unexpectedly", e)
                        "system_rejected"
                    }
                    // MethodChannel results must be delivered on the
                    // platform (UI) thread.
                    runOnUiThread {
                        result.success(mapOf("outcome" to outcome))
                    }
                }
            } catch (e: Exception) {
                Log.e(TAG, "Could not schedule wallpaper work", e)
                result.success(mapOf("outcome" to "system_rejected"))
            }
        }

        // App settings bridge (v1.12.0): after a notification
        // permission denial Android will not show the runtime
        // dialog again, so Settings offers a direct route to
        // this app's notification settings. Returns false on
        // any failure; Dart then shows manual instructions.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.kodrift.mood_weather_app/app_settings"
        ).setMethodCallHandler { call, result ->
            if (call.method != "openNotificationSettings") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val intent =
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(
                                Settings.EXTRA_APP_PACKAGE,
                                packageName
                            )
                    } else {
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS
                        ).setData(Uri.parse("package:$packageName"))
                    }
                startActivity(intent)
                result.success(true)
            } catch (e: Exception) {
                Log.e(TAG, "Could not open notification settings", e)
                result.success(false)
            }
        }
    }

    override fun onDestroy() {
        wallpaperExecutor.shutdown()
        super.onDestroy()
    }

    /**
     * Decodes the mood artwork (WebP) down to screen size — never
     * full resolution — centre-crops it to cover the display,
     * and sets it via WallpaperManager.
     *
     * Returns a stable outcome code for Dart instead of a bare
     * boolean so partial OEM failures can be reported honestly:
     * success, partial_home, partial_lock, decode_failed,
     * not_allowed, or system_rejected.
     */
    private fun setWallpaper(bytes: ByteArray, target: String): String {
        val manager = WallpaperManager.getInstance(applicationContext)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
            !manager.isWallpaperSupported
        ) {
            Log.e(TAG, "Wallpapers are not supported for this user")
            return "not_allowed"
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
            !manager.isSetWallpaperAllowed
        ) {
            Log.e(TAG, "Setting wallpaper is not allowed for this user")
            return "not_allowed"
        }

        val metrics = resources.displayMetrics
        val screenW = metrics.widthPixels.coerceAtLeast(1)
        val screenH = metrics.heightPixels.coerceAtLeast(1)

        val decoded = decodeArtwork(bytes, screenW, screenH)
        if (decoded == null) {
            Log.e(
                TAG,
                "Could not decode wallpaper artwork (${bytes.size} bytes)"
            )
            return "decode_failed"
        }

        // Scale-to-cover + centre-crop to the exact screen size,
        // so the launcher does not stretch or letterbox the art.
        val scale = max(
            screenW.toFloat() / decoded.width,
            screenH.toFloat() / decoded.height
        )
        val scaledW = (decoded.width * scale).roundToInt().coerceAtLeast(screenW)
        val scaledH = (decoded.height * scale).roundToInt().coerceAtLeast(screenH)
        val scaled = if (scaledW == decoded.width && scaledH == decoded.height) {
            decoded
        } else {
            Bitmap.createScaledBitmap(decoded, scaledW, scaledH, true)
        }
        val cropX = ((scaled.width - screenW) / 2)
            .coerceIn(0, max(0, scaled.width - screenW))
        val cropY = ((scaled.height - screenH) / 2)
            .coerceIn(0, max(0, scaled.height - screenH))
        val cropped = Bitmap.createBitmap(
            scaled,
            cropX,
            cropY,
            screenW,
            screenH
        )

        // IMPORTANT (v1.10.1): do not call
        // WallpaperManager.suggestDesiredDimensions() here. That
        // API is for the active home app and requires
        // SET_WALLPAPER_HINTS, which this app intentionally does
        // not hold. In v1.10.0 it threw before setBitmap() was
        // reached, so every wallpaper attempt failed.
        val homeOk: Boolean
        val lockOk: Boolean
        when (target) {
            "home" -> {
                homeOk = setBitmap(manager, cropped, WallpaperManager.FLAG_SYSTEM)
                lockOk = false
                return if (homeOk) "success" else "system_rejected"
            }
            "lock" -> {
                lockOk = setBitmap(manager, cropped, WallpaperManager.FLAG_LOCK)
                if (lockOk) return "success"
                // Some OEM skins reject a lock-only write. Fall
                // back to the home screen and say so honestly.
                homeOk = setBitmap(manager, cropped, WallpaperManager.FLAG_SYSTEM)
                return if (homeOk) "partial_home" else "system_rejected"
            }
            else -> {
                // Apply separately rather than one combined
                // FLAG_SYSTEM or FLAG_LOCK call: if an OEM skin
                // rejects the lock write, the home wallpaper can
                // still succeed and Dart can report partial success.
                homeOk = setBitmap(manager, cropped, WallpaperManager.FLAG_SYSTEM)
                lockOk = setBitmap(manager, cropped, WallpaperManager.FLAG_LOCK)
                return when {
                    homeOk && lockOk -> "success"
                    homeOk -> "partial_home"
                    lockOk -> "partial_lock"
                    else -> "system_rejected"
                }
            }
        }
    }

    private fun decodeArtwork(
        bytes: ByteArray,
        screenW: Int,
        screenH: Int
    ): Bitmap? {
        // Bounds first, then decode with a power-of-two sample
        // size so the bitmap in memory is near screen size.
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)

        if (bounds.outWidth > 0 && bounds.outHeight > 0) {
            var sample = 1
            while (bounds.outWidth / (sample * 2) >= screenW &&
                bounds.outHeight / (sample * 2) >= screenH
            ) {
                sample *= 2
            }
            val sampled = BitmapFactory.decodeByteArray(
                bytes, 0, bytes.size,
                BitmapFactory.Options().apply { inSampleSize = sample }
            )
            if (sampled != null && sampled.width > 0 && sampled.height > 0) {
                return sampled
            }
            Log.e(
                TAG,
                "Sampled wallpaper decode returned no bitmap " +
                    "(sample=$sample, bounds=${bounds.outWidth}x${bounds.outHeight}); " +
                    "retrying without sampling"
            )
        } else {
            Log.e(
                TAG,
                "Wallpaper bounds decode failed " +
                    "(${bounds.outWidth}x${bounds.outHeight}); " +
                    "retrying without sampling"
            )
        }

        // Real fallback for decoder/OEM quirks: one unsampled
        // decode. The artwork is screen-sized WebP, so this is
        // still bounded and only runs if sampled decode failed.
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        return if (decoded != null && decoded.width > 0 && decoded.height > 0) {
            decoded
        } else {
            null
        }
    }

    private fun setBitmap(
        manager: WallpaperManager,
        bitmap: Bitmap,
        flags: Int
    ): Boolean {
        return try {
            val id = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                manager.setBitmap(bitmap, null, true, flags)
            } else {
                @Suppress("DEPRECATION")
                manager.setBitmap(bitmap)
            }
            if (id == 0) {
                Log.e(TAG, "WallpaperManager returned id 0 for flags=$flags")
                false
            } else {
                true
            }
        } catch (e: Exception) {
            Log.e(TAG, "WallpaperManager rejected flags=$flags", e)
            false
        }
        // No explicit recycle: the wallpaper service may still
        // be reading the bitmap after setBitmap returns on some
        // OEM skins. These are screen-sized; GC reclaims them.
    }

    private companion object {
        const val TAG = "MoodWeatherWallpaper"
    }
}
