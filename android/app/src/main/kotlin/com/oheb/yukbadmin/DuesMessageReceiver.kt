package com.oheb.yukbadmin

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Pesan iuran dari server. Diterima di sini, bukan di Flutter, supaya
 * pengingatnya bergambar dan ikonnya berubah walau app tertutup. Pesan lain
 * (tanpa `kind`) tetap ditangani firebase_messaging.
 *
 * Pesan ini tidak berisi `notification`, jadi firebase_messaging tidak ikut
 * menampilkannya, baik app tertutup maupun terbuka.
 */
class DuesMessageReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val kind = intent.getStringExtra("kind") ?: return
        if (kind != REMIND && kind != UPDATE) return
        val store = MoodStore(context)
        // Akun sudah keluar: tagihannya bukan urusan HP ini lagi.
        if (store.account == null) return
        val messageId = intent.getStringExtra("google.message_id")
        if (messageId != null && !store.firstTime(messageId)) return

        val now = System.currentTimeMillis()
        val raw = intent.getStringExtra("unpaid_since")
        val since = raw?.toLongOrNull()
        // Hanya teks kosong yang berarti tidak ada tagihan; isi yang tidak
        // terbaca dibiarkan supaya ekspresinya tidak hilang keliru.
        if (since != null || raw == "") store.setFromServer(since, sentAt(intent) ?: now)

        if (kind == REMIND) {
            val title = intent.getStringExtra("title")
            if (!title.isNullOrEmpty()) {
                PhoneNotifications.show(
                    context,
                    title = title,
                    body = intent.getStringExtra("body"),
                    tag = intent.getStringExtra("topic") ?: messageId,
                    mood = Mood.of(since, now),
                )
            }
        }
        IconSchedule.applyIfIdle(context)
    }

    /** Waktu kirim dari Google, berupa angka atau teks. */
    @Suppress("DEPRECATION")
    private fun sentAt(intent: Intent): Long? =
        intent.extras?.get("google.sent_time")?.toString()?.toLongOrNull()

    private companion object {
        const val REMIND = "iuran"
        const val UPDATE = "iuran_ubah"
    }
}
