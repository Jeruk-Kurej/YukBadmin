package com.oheb.yukbadmin

import android.content.Context
import androidx.core.content.edit

/**
 * Catatan kecil di HP supaya ekspresi ikon dan pengingat iuran tetap benar
 * walau app tidak dibuka.
 */
class MoodStore(context: Context) {
    private val prefs = context.getSharedPreferences("yukbadmin_ikon", Context.MODE_PRIVATE)

    /** Akun yang sedang masuk. Null berarti tidak ada tagihan yang boleh tampil. */
    val account: String? get() = prefs.getString(ACCOUNT, null)

    /** Tanggal batas bayar terlama yang sudah lewat, pukul 00.00. */
    val unpaidSince: Long?
        get() = if (prefs.contains(UNPAID)) prefs.getLong(UNPAID, 0) else null

    /** Ganti akun membuang tagihan akun sebelumnya. */
    fun setAccount(value: String?) = prefs.edit {
        remove(UNPAID)
        remove(CHECKED_AT)
        putString(ACCOUNT, value)
    }

    /** Dari app, yang baru saja membaca data terbaru di server. */
    fun setFromApp(since: Long?, now: Long) = prefs.edit {
        putUnpaid(since)
        putLong(CHECKED_AT, now)
    }

    /**
     * Dari pesan server. Pesan bisa tertahan berhari-hari selama HP mati, jadi
     * yang dikirim sebelum app terakhir membaca data tidak dipakai.
     */
    fun setFromServer(since: Long?, sentAt: Long) {
        if (sentAt < prefs.getLong(CHECKED_AT, 0)) return
        prefs.edit { putUnpaid(since) }
    }

    private fun android.content.SharedPreferences.Editor.putUnpaid(since: Long?) {
        if (since == null) remove(UNPAID) else putLong(UNPAID, since)
    }

    /** True kalau pesan ini belum pernah diterima. Google bisa mengantarnya dua kali. */
    fun firstTime(messageId: String): Boolean {
        val seen = prefs.getString(SEEN, null)?.split('\n') ?: emptyList()
        if (messageId in seen) return false
        prefs.edit { putString(SEEN, (seen + messageId).takeLast(20).joinToString("\n")) }
        return true
    }

    /**
     * Kapan app terakhir membuka layar lain (kamera, galeri, pemotong foto,
     * masuk dengan Google). Disimpan karena app bisa ditutup Android selama
     * kamera terbuka.
     */
    var awaySince: Long
        get() = prefs.getLong(AWAY, 0)
        set(value) = prefs.edit { putLong(AWAY, value) }

    private companion object {
        const val ACCOUNT = "account"
        const val UNPAID = "unpaid_since"
        const val CHECKED_AT = "checked_at"
        const val SEEN = "seen_messages"
        const val AWAY = "away_since"
    }
}
