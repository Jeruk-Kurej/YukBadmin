package com.oheb.yukbadmin

/**
 * Ekspresi ikon app dan gambar notifikasi menurut lama iuran belum dibayar.
 *
 * Aturannya sama dengan AppMood di lib/core/notifications/app_icon.dart.
 * test/app_icon_test.dart membandingkan keduanya, jadi ubah bersamaan.
 */
enum class Mood(val fromDay: Int, val alias: String, val picture: String) {
    NORMAL(0, "MainActivity", "notif_normal"),
    MOHON(1, "IkonMohon", "notif_mohon"),
    CURIGA(3, "IkonCuriga", "notif_curiga"),
    MARAH(7, "IkonMarah", "notif_marah"),
    RETAK(14, "IkonRetak", "notif_retak");

    companion object {
        private const val DAY = 24 * 60 * 60 * 1000L

        /** [unpaidSince]: akhir sesi tertua yang belum dibayar, null kalau tidak ada. */
        fun of(unpaidSince: Long?, now: Long): Mood {
            if (unpaidSince == null) return NORMAL
            val days = (now - unpaidSince) / DAY
            return entries.lastOrNull { days >= it.fromDay } ?: NORMAL
        }
    }
}
