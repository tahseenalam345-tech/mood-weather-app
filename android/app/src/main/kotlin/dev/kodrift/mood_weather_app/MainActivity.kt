package dev.kodrift.mood_weather_app

import android.app.WallpaperManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {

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
                result.success(false)
                return@setMethodCallHandler
            }
            wallpaperExecutor.execute {
                val ok = try {
                    setWallpaper(bytes, target)
                } catch (e: Exception) {
                    false
                }
                // MethodChannel results must be delivered on the
                // platform (UI) thread.
                runOnUiThread { result.success(ok) }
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
     * and sets it via WallpaperManager. Returns false on any
     * failure; the Dart side turns that into a friendly message.
     */
    private fun setWallpaper(bytes: ByteArray, target: String): Boolean {
        val metrics = resources.displayMetrics
        val screenW = metrics.widthPixels.coerceAtLeast(1)
        val screenH = metrics.heightPixels.coerceAtLeast(1)

        // Bounds first, then decode with a power-of-two sample
        // size so the bitmap in memory is near screen size.
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return false

        var sample = 1
        while (bounds.outWidth / (sample * 2) >= screenW &&
            bounds.outHeight / (sample * 2) >= screenH
        ) {
            sample *= 2
        }
        val decoded = BitmapFactory.decodeByteArray(
            bytes, 0, bytes.size,
            BitmapFactory.Options().apply { inSampleSize = sample }
        ) ?: return false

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
        val cropped = Bitmap.createBitmap(
            scaled,
            (scaledW - screenW) / 2,
            (scaledH - screenH) / 2,
            screenW,
            screenH
        )

        val manager = WallpaperManager.getInstance(applicationContext)
        // Suggest the exact size so OEM launchers (HiOS included)
        // do not re-crop unexpectedly.
        manager.suggestDesiredDimensions(screenW, screenH)
        val flags = when (target) {
            "home" -> WallpaperManager.FLAG_SYSTEM
            "lock" -> WallpaperManager.FLAG_LOCK
            else -> WallpaperManager.FLAG_SYSTEM or WallpaperManager.FLAG_LOCK
        }
        // FLAG_LOCK needs API 24; minSdk is 24, but guard anyway
        // so an older device still gets the home wallpaper.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            manager.setBitmap(cropped, null, true, flags)
        } else {
            @Suppress("DEPRECATION")
            manager.setBitmap(cropped)
        }
        // No explicit recycle: the wallpaper service may still
        // be reading the bitmap after setBitmap returns on some
        // OEM skins. These are screen-sized; GC reclaims them.
        return true
    }
}
