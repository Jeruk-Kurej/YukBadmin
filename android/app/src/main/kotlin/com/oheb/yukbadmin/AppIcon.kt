package com.oheb.yukbadmin

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.util.Log

/**
 * Mengganti ikon app di layar HP. Tiap ekspresi adalah satu pintu masuk
 * (activity-alias) di AndroidManifest, dan hanya satu yang menyala.
 */
object AppIcon {
    /**
     * Menyesuaikan ikon dengan lama tagihan. Panggil hanya saat app tidak
     * dipakai: mematikan pintu masuk yang lama bisa menutup app.
     */
    fun apply(context: Context) {
        val wanted = Mood.of(MoodStore(context).unpaidSince, System.currentTimeMillis())
        try {
            if (Mood.entries.all { isOn(context, it) == (it == wanted) }) return
            show(context, wanted)
        } catch (error: Exception) {
            Log.w("YukBadmin", "Ikon gagal diganti, kembali ke ikon biasa", error)
            try {
                show(context, Mood.NORMAL)
            } catch (error: Exception) {
                Log.w("YukBadmin", "Ikon biasa belum bisa dipulihkan", error)
            }
        }
    }

    /** Yang baru dinyalakan dan dipastikan menyala dulu, supaya ikon app tidak pernah hilang. */
    private fun show(context: Context, mood: Mood) {
        if (!isOn(context, mood)) set(context, mood, PackageManager.COMPONENT_ENABLED_STATE_ENABLED)
        check(isOn(context, mood)) { "Ikon ${mood.alias} tidak menyala" }
        for (other in Mood.entries) {
            if (other != mood && isOn(context, other)) {
                set(context, other, PackageManager.COMPONENT_ENABLED_STATE_DISABLED)
            }
        }
    }

    private fun isOn(context: Context, mood: Mood): Boolean =
        when (context.packageManager.getComponentEnabledSetting(component(context, mood))) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            // Belum pernah diganti: ikut AndroidManifest, hanya ikon biasa yang menyala.
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> mood == Mood.NORMAL
            else -> false
        }

    private fun set(context: Context, mood: Mood, state: Int) =
        context.packageManager.setComponentEnabledSetting(
            component(context, mood),
            state,
            PackageManager.DONT_KILL_APP,
        )

    private fun component(context: Context, mood: Mood) =
        ComponentName(context.packageName, "com.oheb.yukbadmin.${mood.alias}")
}
