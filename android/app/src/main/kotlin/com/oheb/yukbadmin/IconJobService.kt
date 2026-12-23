package com.oheb.yukbadmin

import android.app.Activity
import android.app.Application
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Bundle

/** Mengganti ikon saat app tidak dipakai, dijalankan Android sesuai jadwal [IconSchedule]. */
class IconJobService : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        IconSchedule.applyIfIdle(this, afterLeaving = params.jobId == IconSchedule.AFTER_LEAVING)
        return false
    }

    override fun onStopJob(params: JobParameters): Boolean = false
}

/**
 * Kapan ikon boleh diganti. Mengganti ikon bisa membuat Android menutup app,
 * jadi ditunggu sampai app benar-benar ditinggalkan.
 */
object IconSchedule : Application.ActivityLifecycleCallbacks {
    const val AFTER_LEAVING = 7301
    private const val ROUTINE = 7302

    private const val MINUTE = 60 * 1000L

    /** Jeda setelah app ditinggalkan, untuk yang hanya pindah app sebentar. */
    private const val LEAVE_DELAY = 3 * MINUTE

    /** Jeda selama app menunggu kamera, galeri, pemotong foto, atau halaman masuk Google. */
    private const val AWAY_DELAY = 30 * MINUTE

    private var watching = false

    /** Jumlah layar app ini yang sedang terlihat, termasuk layar milik paket lain. */
    private var visible = 0

    fun watch(activity: Activity) {
        if (!watching) {
            watching = true
            activity.application.registerActivityLifecycleCallbacks(this)
        }
        scheduleRoutine(activity)
    }

    /** App membuka layar lain dan kemungkinan masih akan dilanjutkan. */
    fun leftForAnotherScreen(context: Context) {
        MoodStore(context).awaySince = System.currentTimeMillis()
    }

    fun cameBack(context: Context) {
        val store = MoodStore(context)
        if (store.awaySince != 0L) store.awaySince = 0
    }

    /** [afterLeaving]: jeda setelah app ditinggalkan sudah lewat. */
    fun applyIfIdle(context: Context, afterLeaving: Boolean = false) {
        if (visible > 0 || isAway(context)) return
        // Baru saja ditinggalkan: jadwalnya sendiri yang akan mengganti.
        if (!afterLeaving && scheduler(context).getPendingJob(AFTER_LEAVING) != null) return
        AppIcon.apply(context)
    }

    private fun isAway(context: Context): Boolean {
        val since = MoodStore(context).awaySince
        return since != 0L && System.currentTimeMillis() - since in 0 until AWAY_DELAY
    }

    private fun scheduler(context: Context) =
        context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler

    private fun job(context: Context, id: Int) =
        JobInfo.Builder(id, ComponentName(context, IconJobService::class.java))

    /**
     * Dua kali sehari, supaya ekspresinya berlanjut walau app tidak pernah
     * dibuka. Tetap ada setelah HP dinyalakan ulang.
     */
    private fun scheduleRoutine(context: Context) {
        val scheduler = scheduler(context)
        // Menjadwalkan ulang akan mengulang hitungan 12 jamnya dari awal.
        if (scheduler.getPendingJob(ROUTINE) != null) return
        scheduler.schedule(
            job(context, ROUTINE)
                .setPeriodic(12 * 60 * MINUTE)
                .setPersisted(true)
                .build(),
        )
    }

    override fun onActivityStarted(activity: Activity) {
        visible++
        scheduler(activity).cancel(AFTER_LEAVING)
    }

    override fun onActivityStopped(activity: Activity) {
        if (visible > 0) visible--
        if (visible > 0) return
        val delay = if (isAway(activity)) AWAY_DELAY else LEAVE_DELAY
        scheduler(activity).schedule(
            job(activity, AFTER_LEAVING)
                .setMinimumLatency(delay)
                .setOverrideDeadline(delay + 10 * MINUTE)
                .build(),
        )
    }

    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) = Unit
    override fun onActivityResumed(activity: Activity) = Unit
    override fun onActivityPaused(activity: Activity) = Unit
    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit
    override fun onActivityDestroyed(activity: Activity) = Unit
}
