package app.mochy.apple_music.engine

import android.content.Context

/**
 * One engine per process, shared by the Flutter plugin and [app.mochy.apple_music.media.PlaybackService],
 * so playback survives the Flutter engine being detached while the service runs.
 */
internal object EngineHolder {
    @Volatile
    private var engine: AppleMusicEngine? = null

    fun get(context: Context): AppleMusicEngine =
        engine ?: synchronized(this) {
            engine ?: EngineFactory.create(context.applicationContext).also { engine = it }
        }

    fun peek(): AppleMusicEngine? = engine
}
