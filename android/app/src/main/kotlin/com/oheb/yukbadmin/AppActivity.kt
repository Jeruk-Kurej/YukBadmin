package com.oheb.yukbadmin

import android.content.Intent
import android.content.IntentSender
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Satu-satunya layar app. Nama MainActivity dipakai ikon biasa di
 * AndroidManifest, supaya ikon yang sudah ada di layar HP tidak hilang.
 */
class AppActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    /**
     * Topik notifikasi yang membuka app dan belum ditangani Flutter. Kosong
     * kalau topiknya tidak diketahui.
     */
    private var openedTopic: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Dipasang sebelum layar ini terlihat supaya ikut terhitung.
        IconSchedule.watch(this)
        // Dibuka lagi dari daftar aplikasi terakhir bukan ketukan baru.
        val fromRecents = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromRecents) noteOpened(intent)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Layar pembuka bawaan HP memudarkan koknya dulu sebelum pergi,
            // padahal app melanjutkan kok yang sama. Dilepas langsung supaya
            // koknya tidak berkedip dan awal animasinya tidak tertutup.
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
        super.onCreate(savedInstanceState)
        lockPhoneToPortrait(resources.configuration)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yukbadmin/hp").also {
            it.setMethodCallHandler(::handle)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        noteOpened(intent)
        if (openedTopic != null) channel?.invokeMethod("opened", null)
    }

    private fun noteOpened(intent: Intent) {
        if (intent.getBooleanExtra(PhoneNotifications.EXTRA_OPENED, false)) {
            openedTopic = intent.getStringExtra(PhoneNotifications.EXTRA_TOPIC).orEmpty()
        }
    }

    /** Pasangannya di app_icon.dart, phone_notifications.dart, dan main.dart. */
    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val store = MoodStore(this)
        when (call.method) {
            "account" -> {
                val account = call.arguments as String?
                val before = store.account
                if (account != before) {
                    store.setAccount(account)
                    if (before != null) PhoneNotifications.clearDues(this)
                }
                result.success(null)
            }
            "unpaid" -> {
                // Ikonnya sendiri baru diganti setelah app ditinggalkan.
                if (store.account != null) {
                    store.setFromApp((call.arguments as Number?)?.toLong(), System.currentTimeMillis())
                }
                result.success(null)
            }
            "show" -> {
                PhoneNotifications.show(
                    this,
                    title = call.argument<String>("title").orEmpty(),
                    body = call.argument<String>("body"),
                    id = call.argument<Int>("id") ?: 0,
                    topic = call.argument<String>("topic"),
                )
                result.success(null)
            }
            "takeOpened" -> {
                result.success(openedTopic)
                openedTopic = null
            }
            "version" -> result.success(Build.VERSION.SDK_INT)
            else -> result.notImplemented()
        }
    }

    // Semua layar lain yang dibuka app (kamera, galeri, pemotong foto, masuk
    // dengan Google, browser) lewat salah satu dari dua fungsi ini.
    @Suppress("DEPRECATION")
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        super.startActivityForResult(intent, requestCode, options)
        IconSchedule.leftForAnotherScreen(this)
    }

    @Suppress("DEPRECATION")
    override fun startIntentSenderForResult(
        intent: IntentSender,
        requestCode: Int,
        fillInIntent: Intent?,
        flagsMask: Int,
        flagsValues: Int,
        extraFlags: Int,
        options: Bundle?,
    ) {
        super.startIntentSenderForResult(
            intent, requestCode, fillInIntent, flagsMask, flagsValues, extraFlags, options,
        )
        IconSchedule.leftForAnotherScreen(this)
    }

    override fun onResume() {
        super.onResume()
        IconSchedule.cameBack(this)
    }

    /** HP lipat yang dibuka jadi selebar tablet boleh diputar lagi. */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        lockPhoneToPortrait(newConfig)
    }

    /** HP dikunci tegak; tablet (sisi terpendek 600 dp ke atas) bebas. */
    private fun lockPhoneToPortrait(config: Configuration) {
        requestedOrientation =
            if (config.smallestScreenWidthDp < 600) {
                ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
            } else {
                ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
            }
    }
}
