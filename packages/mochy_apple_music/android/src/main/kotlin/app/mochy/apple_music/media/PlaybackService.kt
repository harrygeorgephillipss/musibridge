package app.mochy.apple_music.media

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.drawable.Icon
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import app.mochy.apple_music.R
import app.mochy.apple_music.engine.AppleMusicEngine
import app.mochy.apple_music.engine.EngineHolder
import app.mochy.apple_music.engine.EngineListener
import app.mochy.apple_music.engine.EngineSnapshot
import java.net.HttpURLConnection
import java.net.URI
import java.util.concurrent.Executors

/**
 * Keeps Apple Music playback alive in the background and gives it a system
 * presence: a [MediaSession] (lock screen, Bluetooth and headset buttons,
 * Android Auto/Wear media controls, the quick-settings media player) and a
 * media-style notification.
 *
 * Audio focus, the "audio becoming noisy" pause and wake/Wi-Fi locks are
 * handled inside Apple's MediaPlayerController, so this service doesn't
 * request audio focus (a second request from the same app would take focus
 * from Apple's player).
 */
class PlaybackService : Service() {

    private lateinit var engine: AppleMusicEngine
    private lateinit var session: MediaSession
    private lateinit var notifications: NotificationManager
    private val main = Handler(Looper.getMainLooper())
    private val artworkLoader = Executors.newSingleThreadExecutor()
    private var artworkUrl: String? = null
    private var artwork: Bitmap? = null
    private var foreground = false
    private var last = EngineSnapshot()

    private val listener = object : EngineListener {
        override fun onState(snapshot: EngineSnapshot) = render(snapshot)
        override fun onError(code: String, message: String) = Unit
    }

    override fun onCreate() {
        super.onCreate()
        engine = EngineHolder.get(this)
        notifications = getSystemService(NotificationManager::class.java)
        createChannel()
        session = MediaSession(this, "MochyAppleMusic").apply {
            setCallback(SessionCallback(), main)
            launchIntent()?.let { setSessionActivity(it) }
        }
        engine.addListener(listener)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_PLAY -> runCatching { engine.play() }
            ACTION_PAUSE -> engine.pause()
            ACTION_NEXT -> runCatching { engine.next() }
            ACTION_PREVIOUS -> runCatching { engine.previous() }
            ACTION_DISMISS -> {
                engine.pause()
                stopSelf()
                return START_NOT_STICKY
            }
        }
        // Started with startForegroundService: go to the foreground straight away,
        // then render() moves out of it if playback isn't running.
        enterForeground(buildNotification(last.takeIf { it.current != null } ?: engine.snapshot()))
        render(engine.snapshot())
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onTaskRemoved(rootIntent: Intent?) {
        if (last.status != "playing") stopSelf()
    }

    override fun onDestroy() {
        engine.removeListener(listener)
        session.isActive = false
        session.release()
        artworkLoader.shutdownNow()
        super.onDestroy()
    }

    // ---- Rendering ----------------------------------------------------------------

    private fun render(s: EngineSnapshot) {
        last = s
        val current = s.current
        if (current == null || s.status == "stopped" || s.status == "idle") {
            session.isActive = false
            leaveForeground(removeNotification = true)
            stopSelf()
            return
        }
        session.isActive = true
        session.setPlaybackState(playbackState(s))
        session.setMetadata(metadata(s))
        loadArtwork(current.artworkUrl)
        val notification = buildNotification(s)
        if (s.status == "playing" || s.status == "loading") {
            enterForeground(notification)
        } else {
            // Paused or failed: keep the notification so playback can resume, but
            // let the system reclaim the service.
            leaveForeground(removeNotification = false)
            notifications.notify(NOTIFICATION_ID, notification)
        }
    }

    private fun playbackState(s: EngineSnapshot): PlaybackState {
        val state = when (s.status) {
            "playing" -> if (s.buffering) PlaybackState.STATE_BUFFERING else PlaybackState.STATE_PLAYING
            "paused" -> PlaybackState.STATE_PAUSED
            "loading" -> PlaybackState.STATE_CONNECTING
            "error" -> PlaybackState.STATE_ERROR
            else -> PlaybackState.STATE_STOPPED
        }
        var actions = PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or
            PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_STOP
        if (s.canSkipNext) actions = actions or PlaybackState.ACTION_SKIP_TO_NEXT
        if (s.canSkipPrevious) actions = actions or PlaybackState.ACTION_SKIP_TO_PREVIOUS
        if (s.canSeek) actions = actions or PlaybackState.ACTION_SEEK_TO
        return PlaybackState.Builder()
            .setActions(actions)
            .setState(state, s.positionMs, if (s.status == "playing") 1f else 0f, SystemClock.elapsedRealtime())
            .build()
    }

    private fun metadata(s: EngineSnapshot): MediaMetadata {
        val c = s.current!!
        return MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_MEDIA_ID, c.id)
            .putString(MediaMetadata.METADATA_KEY_TITLE, c.title.orEmpty())
            .putString(MediaMetadata.METADATA_KEY_ARTIST, c.artist.orEmpty())
            .putString(MediaMetadata.METADATA_KEY_ALBUM, c.album.orEmpty())
            .putLong(MediaMetadata.METADATA_KEY_DURATION, s.durationMs ?: c.durationMs ?: -1L)
            .apply { if (artworkUrl == c.artworkUrl) artwork?.let { putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, it) } }
            .build()
    }

    private fun buildNotification(s: EngineSnapshot): Notification {
        val c = s.current
        val playing = s.status == "playing" || s.status == "loading"
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(this, CHANNEL_ID) else legacyBuilder()
        builder
            .setSmallIcon(R.drawable.mochy_am_notification)
            .setContentTitle(c?.title ?: getString(R.string.mochy_am_app_name))
            .setContentText(c?.artist.orEmpty())
            .setSubText(c?.album)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setShowWhen(false)
            .setOnlyAlertOnce(true)
            .setDeleteIntent(serviceIntent(ACTION_DISMISS))
            .addAction(action(android.R.drawable.ic_media_previous, R.string.mochy_am_previous, ACTION_PREVIOUS))
            .addAction(
                if (playing) action(android.R.drawable.ic_media_pause, R.string.mochy_am_pause, ACTION_PAUSE)
                else action(android.R.drawable.ic_media_play, R.string.mochy_am_play, ACTION_PLAY),
            )
            .addAction(action(android.R.drawable.ic_media_next, R.string.mochy_am_next, ACTION_NEXT))
            .setStyle(Notification.MediaStyle().setMediaSession(session.sessionToken).setShowActionsInCompactView(0, 1, 2))
        launchIntent()?.let { builder.setContentIntent(it) }
        if (artworkUrl == c?.artworkUrl) artwork?.let { builder.setLargeIcon(it) }
        return builder.build()
    }

    @Suppress("DEPRECATION")
    private fun legacyBuilder() = Notification.Builder(this).setPriority(Notification.PRIORITY_LOW)

    private fun action(icon: Int, title: Int, action: String): Notification.Action =
        Notification.Action.Builder(Icon.createWithResource(this, icon), getString(title), serviceIntent(action)).build()

    private fun serviceIntent(action: String): PendingIntent =
        PendingIntent.getService(
            this,
            action.hashCode(),
            Intent(this, PlaybackService::class.java).setAction(action),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    private fun launchIntent(): PendingIntent? {
        val launch = packageManager.getLaunchIntentForPackage(packageName) ?: return null
        launch.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(this, 0, launch, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    private fun enterForeground(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        foreground = true
    }

    private fun leaveForeground(removeNotification: Boolean) {
        if (foreground || removeNotification) {
            stopForeground(if (removeNotification) STOP_FOREGROUND_REMOVE else STOP_FOREGROUND_DETACH)
            foreground = false
        }
        if (removeNotification) notifications.cancel(NOTIFICATION_ID)
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(CHANNEL_ID, getString(R.string.mochy_am_channel_name), NotificationManager.IMPORTANCE_LOW).apply {
            setShowBadge(false)
        }
        notifications.createNotificationChannel(channel)
    }

    /** Artwork comes from Apple's catalogue image CDN (public images, not audio). */
    private fun loadArtwork(url: String?) {
        if (url == null || url == artworkUrl) return
        artworkUrl = url
        artwork = null
        artworkLoader.execute {
            val bitmap = runCatching {
                val connection = URI(url).toURL().openConnection() as HttpURLConnection
                connection.connectTimeout = 10_000
                connection.readTimeout = 10_000
                try {
                    connection.inputStream.use { BitmapFactory.decodeStream(it) }
                } finally {
                    connection.disconnect()
                }
            }.getOrNull()
            main.post {
                if (url == artworkUrl && bitmap != null) {
                    artwork = bitmap
                    render(last)
                }
            }
        }
    }

    private inner class SessionCallback : MediaSession.Callback() {
        override fun onPlay() {
            runCatching { engine.play() }
        }

        override fun onPause() = engine.pause()

        override fun onStop() {
            engine.stop()
        }

        override fun onSkipToNext() {
            runCatching { engine.next() }
        }

        override fun onSkipToPrevious() {
            runCatching { engine.previous() }
        }

        override fun onSeekTo(pos: Long) {
            runCatching { engine.seekTo(pos) }
        }
    }

    companion object {
        private const val CHANNEL_ID = "mochy_apple_music_playback"
        private const val NOTIFICATION_ID = 0x4d414d
        private const val ACTION_PLAY = "app.mochy.apple_music.PLAY"
        private const val ACTION_PAUSE = "app.mochy.apple_music.PAUSE"
        private const val ACTION_NEXT = "app.mochy.apple_music.NEXT"
        private const val ACTION_PREVIOUS = "app.mochy.apple_music.PREVIOUS"
        private const val ACTION_DISMISS = "app.mochy.apple_music.DISMISS"

        /** Called from a user action in the app (play), so starting a foreground service is allowed. */
        fun start(context: Context) {
            val intent = Intent(context, PlaybackService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent) else context.startService(intent)
        }
    }
}
