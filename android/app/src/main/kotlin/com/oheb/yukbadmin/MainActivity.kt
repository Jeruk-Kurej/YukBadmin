package com.oheb.yukbadmin

import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Bundle
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        lockPhoneToPortrait(resources.configuration)
    }

    /** HP lipat yang dibuka jadi selebar tablet boleh diputar lagi. */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        lockPhoneToPortrait(newConfig)
    }

    /** Bilah disembunyikan lagi setiap kali app kembali ke depan. */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) updateNavigationButtons()
    }

    /**
     * Tombol kembali, home, dan aplikasi terakhir disembunyikan supaya isi app
     * dapat layar penuh. Geser ke atas dari tepi bawah memunculkannya sebentar.
     *
     * HP dengan navigasi gestur dibiarkan: di sana hanya ada garis tipis, dan
     * menyembunyikannya membuat pengguna harus menggeser dua kali untuk pulang.
     */
    private fun updateNavigationButtons() {
        val bars = WindowInsetsControllerCompat(window, window.decorView)
        if (hasNavigationButtons() && resources.configuration.smallestScreenWidthDp < 600) {
            bars.systemBarsBehavior =
                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            bars.hide(WindowInsetsCompat.Type.navigationBars())
        } else {
            bars.show(WindowInsetsCompat.Type.navigationBars())
        }
    }

    /** Pengaturan navigasi HP: 0 tiga tombol, 1 dua tombol, 2 gestur. */
    private fun hasNavigationButtons(): Boolean {
        val id = resources.getIdentifier("config_navBarInteractionMode", "integer", "android")
        return id == 0 || resources.getInteger(id) != 2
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
