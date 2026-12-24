package com.oheb.yukbadmin

/**
 * Tahap ikon app dan gambar notifikasi menurut lama iuran lewat batas bayar:
 * nota di samping logo yang tersulut, terbakar, lalu membeku.
 *
 * Aturannya sama dengan AppMood di lib/core/notifications/app_icon.dart.
 * test/app_icon_test.dart membandingkan keduanya, jadi ubah bersamaan.
 *
 * Nama alias tidak boleh diganti atau dihapus: HP yang ikonnya sedang memakai
 * alias itu akan kehilangan ikon app setelah diperbarui.
 */
enum class Mood(val fromDay: Int, val alias: String, val picture: String) {
    NORMAL(0, "MainActivity", "notif_normal"),
    MOHON(1, "IkonMohon", "notif_mohon"),
    CURIGA(3, "IkonCuriga", "notif_curiga"),
    MARAH(7, "IkonMarah", "notif_marah"),
    RETAK(14, "IkonRetak", "notif_retak"),
    BEKU(30, "IkonBeku", "notif_beku");

    companion object {
        private const val DAY = 24 * 60 * 60 * 1000L

        /**
         * [unpaidSince]: tanggal batas bayar terlama yang sudah lewat, pukul
         * 00.00. Null kalau tidak ada yang telat.
         */
        fun of(unpaidSince: Long?, now: Long): Mood {
            if (unpaidSince == null) return NORMAL
            val days = (now - unpaidSince) / DAY
            return entries.lastOrNull { days >= it.fromDay } ?: NORMAL
        }
    }
}
