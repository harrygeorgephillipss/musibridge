package app.mochy.apple_music.engine

import android.content.Context
import android.content.Intent
import app.mochy.apple_music.EngineException
import app.mochy.apple_music.ErrorCodes

/**
 * Compiled when Apple's MusicKit AARs are not in `android/musickit-sdk/`.
 * Catalogue browsing (Dart + Cloud Functions) still works; sign-in and playback
 * report SDK_UNAVAILABLE instead of pretending to work.
 */
internal object EngineFactory {
    fun create(context: Context): AppleMusicEngine = UnavailableEngine
}

private object UnavailableEngine : AppleMusicEngine {
    private fun unavailable(): Nothing =
        throw EngineException(ErrorCodes.SDK_UNAVAILABLE, "This build doesn't include Apple's MusicKit SDK for Android.")

    override val sdkAvailable = false
    override fun capabilities() = EngineCapabilities(sdkAvailable = false, queueInsertion = false, queueEditing = false, stationPlayback = false)
    override fun createAuthIntent(developerToken: String, startScreenMessage: String?): Intent = unavailable()
    override fun parseAuthResult(data: Intent?): AuthOutcome = unavailable()
    override fun setTokens(developerToken: String, musicUserToken: String) = Unit
    override fun clearTokens() = Unit
    override fun playSongs(ids: List<String>, startIndex: Int, startPositionMs: Long?, shuffle: Boolean, playWhenReady: Boolean) = unavailable()
    override fun play() = unavailable()
    override fun pause() = Unit
    override fun stop() = Unit
    override fun next() = unavailable()
    override fun previous() = unavailable()
    override fun seekTo(positionMs: Long) = unavailable()
    override fun setShuffle(enabled: Boolean) = unavailable()
    override fun setRepeat(mode: String) = unavailable()
    override fun insertSongs(ids: List<String>, afterCurrent: Boolean) = unavailable()
    override fun skipToIndex(index: Int) = unavailable()
    override fun removeAt(index: Int) = unavailable()
    override fun moveItem(from: Int, to: Int) = unavailable()
    override fun snapshot() = EngineSnapshot()
    override fun addListener(listener: EngineListener) = Unit
    override fun removeListener(listener: EngineListener) = Unit
    override fun release() = Unit
}
