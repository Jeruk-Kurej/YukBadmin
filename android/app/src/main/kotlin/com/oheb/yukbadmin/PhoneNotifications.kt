package com.oheb.yukbadmin

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/** Notifikasi yang ditampilkan langsung oleh app, tanpa menunggu Flutter. */
object PhoneNotifications {
    /** Penanda di Intent bahwa app dibuka dengan mengetuk notifikasi. */
    const val EXTRA_OPENED = "yukbadmin_notifikasi"

    /** Topik notifikasi yang diketuk, menentukan halaman yang dibuka. */
    const val EXTRA_TOPIC = "yukbadmin_topik"

    /** Awalan topik pengingat iuran dari server. */
    private const val DUES_TOPIC = "iuran|"

    /** Saluran dan setelannya sama dengan phone_notifications.dart. */
    private const val CHANNEL = "yukbadmin_umum"

    /**
     * [tag] yang sama menggantikan notifikasi sebelumnya. [mood] memberi gambar
     * di sisi kanan, sama dengan ikon app-nya.
     */
    fun show(
        context: Context,
        title: String,
        body: String?,
        id: Int = 0,
        tag: String? = null,
        mood: Mood? = null,
        topic: String? = tag,
    ) {
        val compat = NotificationManagerCompat.from(context)
        // Izin notifikasi belum diberikan, atau dimatikan di pengaturan HP.
        if (!compat.areNotificationsEnabled()) return
        compat.createNotificationChannel(
            NotificationChannelCompat.Builder(CHANNEL, NotificationManagerCompat.IMPORTANCE_HIGH)
                .setName("Pemberitahuan YukBadmin")
                .setDescription("Pengingat sesi, iuran, dan kabar dari PB-mu.")
                .setVibrationEnabled(true)
                .build(),
        )
        val builder = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_shuttle)
            .setColor(context.getColor(R.color.night))
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(openApp(context, topic))
        mood?.let { picture(context, it) }?.let(builder::setLargeIcon)
        manager(context).notify(tag, id, builder.build())
    }

    /** Menutup pengingat iuran yang masih tampil, saat akunnya keluar. */
    fun clearDues(context: Context) {
        val manager = manager(context)
        for (shown in manager.activeNotifications) {
            if (shown.tag?.startsWith(DUES_TOPIC) == true) manager.cancel(shown.tag, shown.id)
        }
    }

    /**
     * Menuju layar aslinya, bukan salah satu ikon: ikon yang menyala saat
     * notifikasi dibuat bisa sudah dimatikan waktu notifikasinya diketuk.
     */
    private fun openApp(context: Context, topic: String?): PendingIntent = PendingIntent.getActivity(
        context,
        // Tiap topik punya Intent sendiri, supaya tidak saling menimpa.
        topic.hashCode(),
        Intent(context, AppActivity::class.java)
            .putExtra(EXTRA_OPENED, true)
            .putExtra(EXTRA_TOPIC, topic)
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP,
            ),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    /** Dicari lewat nama; daftarnya dijaga di res/raw/keep.xml. */
    private fun picture(context: Context, mood: Mood) =
        context.resources.getIdentifier(mood.picture, "drawable", context.packageName)
            .takeIf { it != 0 }
            ?.let { BitmapFactory.decodeResource(context.resources, it) }

    private fun manager(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
}
