package io.github.albigand.studio_musicale

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/** Tiene vivo il metronomo a schermo spento. Il suono lo produce sempre Dart: qui ci sono solo notifica, risveglio e telefonate. */
class MetronomeService : Service() {
    companion object {
        private const val CHANNEL = "metronome"
        private const val ACTION_STOP = "stop"

        /** Chiamata quando l'utente preme Ferma o un'altra app prende l'audio. */
        var onStopRequested: ((String?) -> Unit)? = null
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private var focus: AudioFocusRequest? = null
    private val audio by lazy { getSystemService(AUDIO_SERVICE) as AudioManager }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            quit()
            return START_NOT_STICKY
        }
        val notification = notification(intent)
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(1, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(1, notification)
        }
        if (wakeLock == null) {
            val power = getSystemService(POWER_SERVICE) as PowerManager
            // il limite di quattro ore evita di scaricare il telefono se ci si dimentica
            wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "$packageName:metronome").apply { acquire(4 * 60 * 60 * 1000L) }
            takeFocus()
        }
        return START_NOT_STICKY
    }

    private fun takeFocus() {
        if (Build.VERSION.SDK_INT < 26) return
        focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
            .setOnAudioFocusChangeListener { change ->
                if (change == AudioManager.AUDIOFOCUS_LOSS || change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) quit("audio")
            }
            .build()
            .also { if (audio.requestAudioFocus(it) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) quit("audio") }
    }

    private fun notification(intent: Intent?): Notification {
        val title = intent?.getStringExtra("title") ?: "Metronomo"
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(NotificationChannel(CHANNEL, title, NotificationManager.IMPORTANCE_LOW))
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val open = PendingIntent.getActivity(this, 0, packageManager.getLaunchIntentForPackage(packageName), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(this, 1, Intent(this, MetronomeService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        return builder
            .setSmallIcon(R.drawable.ic_metronome)
            .setContentTitle(title)
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(Notification.Action.Builder(0, intent?.getStringExtra("stop") ?: "Ferma", stop).build())
            .build()
    }

    /** [reason] = "audio" se un'altra app o una chiamata ha preso l'uscita audio. */
    private fun quit(reason: String? = null) {
        onStopRequested?.invoke(reason)
        stopSelf()
    }

    /** App tolta dalle recenti: il motore audio sta per chiudersi, la notifica non deve restare. */
    override fun onTaskRemoved(rootIntent: Intent?) = stopSelf()

    override fun onDestroy() {
        wakeLock?.let { if (it.isHeld) it.release() }
        if (Build.VERSION.SDK_INT >= 26) focus?.let { audio.abandonAudioFocusRequest(it) }
        super.onDestroy()
    }
}
