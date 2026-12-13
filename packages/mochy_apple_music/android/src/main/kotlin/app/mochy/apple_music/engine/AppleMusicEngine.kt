package app.mochy.apple_music.engine

import android.content.Intent

/**
 * Playback and sign-in, independent of whether Apple's MusicKit AARs are in the
 * build. `src/musickit` implements it with Apple's SDK; `src/nomusickit`
 * reports [sdkAvailable] = false and refuses every operation.
 *
 * All calls happen on the main thread; listeners are called on the main thread.
 */
internal interface AppleMusicEngine {
    val sdkAvailable: Boolean

    /** What the SDK in this build can do; sent to Dart as `getCapabilities`. */
    fun capabilities(): EngineCapabilities

    /** Intent for Apple's sign-in flow (in the Apple Music app). */
    fun createAuthIntent(developerToken: String, startScreenMessage: String?): Intent

    fun parseAuthResult(data: Intent?): AuthOutcome

    /** Tokens are held in memory only. Dart keeps the user token in encrypted storage. */
    fun setTokens(developerToken: String, musicUserToken: String)
    fun clearTokens()

    fun playSongs(ids: List<String>, startIndex: Int, startPositionMs: Long?, shuffle: Boolean, playWhenReady: Boolean)
    fun play()
    fun pause()
    fun stop()
    fun next()
    fun previous()
    fun seekTo(positionMs: Long)
    fun setShuffle(enabled: Boolean)
    fun setRepeat(mode: String)
    fun insertSongs(ids: List<String>, afterCurrent: Boolean)
    fun skipToIndex(index: Int)
    fun removeAt(index: Int)
    fun moveItem(from: Int, to: Int)

    fun snapshot(): EngineSnapshot
    fun addListener(listener: EngineListener)
    fun removeListener(listener: EngineListener)
    fun release()
}

internal data class EngineCapabilities(
    val sdkAvailable: Boolean,
    val queueInsertion: Boolean,
    val queueEditing: Boolean,
    val stationPlayback: Boolean,
)

internal sealed class AuthOutcome {
    data class Success(val musicUserToken: String) : AuthOutcome()
    data class Failure(val code: String, val message: String) : AuthOutcome()
}

internal interface EngineListener {
    fun onState(snapshot: EngineSnapshot)
    fun onError(code: String, message: String)
}

internal data class QueueEntry(
    val id: String,
    val title: String?,
    val artist: String?,
    val album: String?,
    val durationMs: Long?,
    val artworkUrl: String?,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "title" to title,
        "artist" to artist,
        "album" to album,
        "durationMs" to durationMs,
    )
}

/** Values are exactly what Apple's controller reports. */
internal data class EngineSnapshot(
    /** idle | loading | playing | paused | stopped | error */
    val status: String = "idle",
    val buffering: Boolean = false,
    val positionMs: Long = 0,
    val durationMs: Long? = null,
    val index: Int = -1,
    val shuffle: Boolean = false,
    /** off | one | all */
    val repeat: String = "off",
    val queue: List<QueueEntry> = emptyList(),
    val canSkipNext: Boolean = false,
    val canSkipPrevious: Boolean = false,
    val canSeek: Boolean = false,
) {
    val current: QueueEntry? get() = queue.getOrNull(index)

    fun toMap(): Map<String, Any?> = mapOf(
        "event" to "state",
        "status" to status,
        "buffering" to buffering,
        "positionMs" to positionMs,
        "durationMs" to durationMs,
        "index" to index,
        "shuffle" to shuffle,
        "repeat" to repeat,
        "queue" to queue.map { it.toMap() },
    )
}
