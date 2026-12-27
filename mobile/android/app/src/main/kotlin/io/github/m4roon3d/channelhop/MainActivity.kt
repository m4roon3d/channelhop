package io.github.m4roon3d.channelhop

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PictureInPictureParams
import android.app.UiModeManager
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Color
import android.media.MediaMetadataRetriever
import android.net.ConnectivityManager
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.telephony.TelephonyManager
import android.util.Rational
import android.view.WindowManager
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.renderer.FlutterRenderer
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.TimeZone
import java.util.concurrent.Executors

/**
 * The few things channelhop needs from Android itself: the small window, which country and time zone
 * the phone is in, whether the connection is metered, the first picture out of a piece of video,
 * and alarms for show reminders (Reminders.kt).
 */
class MainActivity : AudioServiceActivity() {
    private var channel: MethodChannel? = null
    private var launch = ""
    private var armed = false
    private var shape = Rational(16, 9)
    private var started = false
    private var asked = false
    private val work = Executors.newFixedThreadPool(2)
    private val main = Handler(Looper.getMainLooper())
    private var wide: WifiManager.MulticastLock? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        launch = linked(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val id = linked(intent)
        if (id.isNotEmpty()) channel?.invokeMethod("link", id)
    }

    /** channelhop://watch/ID, or nothing. */
    private fun linked(i: Intent?): String {
        val u = i?.data ?: return ""
        return if (i.action == Intent.ACTION_VIEW && u.scheme == "channelhop" && u.host == "watch") u.lastPathSegment ?: "" else ""
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        // Live streams change size as the connection does. Flutter's newer video path ignores a frame's size
        // (flutter/flutter#144407), leaving a small picture in the corner of the old one. This one respects it,
        // and needs the OpenGL renderer, which the manifest asks for.
        FlutterRenderer.debugForceSurfaceProducerGlTextures = true
        super.configureFlutterEngine(flutterEngine)
        playingChannel()
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "channelhop/device").also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "launch" -> {
                        result.success(launch)
                        launch = ""
                    }
                    "zone" -> result.success(TimeZone.getDefault().id)
                    "tv" -> result.success(
                        packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK) ||
                            getSystemService(UiModeManager::class.java)?.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION
                    )
                    "country" -> result.success(getSystemService(TelephonyManager::class.java)?.networkCountryIso ?: "")
                    "metered" -> result.success(getSystemService(ConnectivityManager::class.java)?.isActiveNetworkMetered ?: true)
                    "awake" -> {
                        if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(null)
                    }
                    "notifications" -> {
                        askOnce()
                        result.success(null)
                    }
                    "arm" -> {
                        armed = call.argument<Boolean>("on") == true
                        shape = allowed(call.argument<Int>("w") ?: 16, call.argument<Int>("h") ?: 9)
                        if (Build.VERSION.SDK_INT >= 26 && canShrink()) setPictureInPictureParams(params())
                        result.success(null)
                    }
                    "shrink" -> result.success(shrink())
                    "remind" -> {
                        askOnce()
                        Reminders.set(
                            applicationContext,
                            call.argument<Int>("key")!!,
                            call.argument<String>("id")!!,
                            call.argument<String>("title")!!,
                            call.argument<String>("text")!!,
                            call.argument<Number>("at")!!.toLong(),
                        )
                        result.success(null)
                    }
                    "forget" -> {
                        Reminders.clear(applicationContext, (call.arguments as Number).toInt())
                        result.success(null)
                    }
                    "multicast" -> {
                        // Lets the app hear TVs answering everyone on the Wi-Fi while it looks for them
                        try {
                            if (call.arguments == true) {
                                wide = wide ?: applicationContext.getSystemService(WifiManager::class.java)?.createMulticastLock("channelhop-tvs")?.apply { setReferenceCounted(false) }
                                wide?.acquire()
                            } else wide?.release()
                        } catch (e: Exception) {}
                        result.success(null)
                    }
                    "picture" -> {
                        val from = call.argument<String>("from")!!
                        val to = call.argument<String>("to")!!
                        work.execute {
                            val ok = try { picture(File(from), File(to)) } catch (e: Exception) { false }
                            main.post { result.success(ok) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    // ---- the small window ----

    private fun canShrink() = packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    /** Android refuses windows wider than 2.39:1 or taller than 1:2.39. */
    private fun allowed(w: Int, h: Int): Rational {
        val r = w.toDouble() / maxOf(1, h)
        return if (w <= 0 || h <= 0 || r > 2.35 || r < 0.45) Rational(16, 9) else Rational(w, h)
    }

    private fun params(): PictureInPictureParams {
        val b = PictureInPictureParams.Builder().setAspectRatio(shape)
        if (Build.VERSION.SDK_INT >= 31) b.setAutoEnterEnabled(armed).setSeamlessResizeEnabled(true)
        return b.build()
    }

    private fun shrink(): Boolean = try {
        Build.VERSION.SDK_INT >= 26 && canShrink() && enterPictureInPictureMode(params())
    } catch (e: IllegalStateException) {
        false
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Android 12 and later shrink by themselves once armed
        if (armed && Build.VERSION.SDK_INT in 26..30) shrink()
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        // Closing the window leaves the app stopped; expanding it brings it back started
        channel?.invokeMethod("window", mapOf("on" to isInPictureInPictureMode, "closed" to (!isInPictureInPictureMode && !started)))
    }

    override fun onStart() {
        started = true
        super.onStart()
    }

    override fun onStop() {
        started = false
        super.onStop()
    }

    override fun onDestroy() {
        try { wide?.release() } catch (e: Exception) {}
        work.shutdown()
        super.onDestroy()
    }

    // ---- notifications ----

    /** Made here first, so it is quiet but still shows on the lock screen of phones that hide silent notifications. */
    private fun playingChannel() {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = getSystemService(NotificationManager::class.java) ?: return
        if (nm.getNotificationChannel(PLAYING) != null) return
        nm.createNotificationChannel(
            NotificationChannel(PLAYING, "Now playing", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Play, pause and hop channels from the lock screen"
                setSound(null, null)
                enableVibration(false)
                enableLights(false)
                setShowBadge(false)
                lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
            }
        )
    }

    /** Lock-screen controls need notifications. Asked the first time something plays, once per start. */
    private fun askOnce() {
        if (asked || Build.VERSION.SDK_INT < 33) return
        asked = true
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7)
        }
    }

    // ---- live pictures ----

    /** Writes the first frame as a small JPEG. False when there is none, or it is all but black. */
    private fun picture(from: File, to: File): Boolean {
        val r = MediaMetadataRetriever()
        try {
            r.setDataSource(from.path)
            val full = r.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC) ?: return false
            val w = 480
            val h = maxOf(1, full.height * w / maxOf(1, full.width))
            val small = Bitmap.createScaledBitmap(full, w, h, true)
            var light = 0L
            var n = 0
            for (y in 0 until h step 12) for (x in 0 until w step 12) {
                val p = small.getPixel(x, y)
                light += Color.red(p) + Color.green(p) + Color.blue(p)
                n++
            }
            if (n == 0 || light / n < 36) return false
            FileOutputStream(to).use { small.compress(Bitmap.CompressFormat.JPEG, 78, it) }
            return true
        } finally {
            r.release()
        }
    }

    private companion object {
        const val PLAYING = "io.github.m4roon3d.channelhop.playing"
    }
}
