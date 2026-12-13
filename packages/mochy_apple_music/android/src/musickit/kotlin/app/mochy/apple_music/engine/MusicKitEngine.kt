package app.mochy.apple_music.engine

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import app.mochy.apple_music.EngineException
import app.mochy.apple_music.ErrorCodes
import com.apple.android.music.playback.controller.MediaPlayerController
import com.apple.android.music.playback.controller.MediaPlayerControllerFactory
import com.apple.android.music.playback.model.MediaItemType
import com.apple.android.music.playback.model.MediaPlayerException
import com.apple.android.music.playback.model.PlaybackQueueMoveTargetType
import com.apple.android.music.playback.model.PlaybackRepeatMode
import com.apple.android.music.playback.model.PlaybackShuffleMode
import com.apple.android.music.playback.model.PlaybackState
import com.apple.android.music.playback.model.PlayerMediaItem
import com.apple.android.music.playback.model.PlayerQueueItem
import com.apple.android.music.playback.queue.CatalogPlaybackQueueItemProvider
import com.apple.android.music.playback.queue.PlaybackQueueInsertionType
import com.apple.android.music.playback.queue.PlaybackQueueItemProvider
import com.apple.android.sdk.authentication.AuthenticationFactory
import com.apple.android.sdk.authentication.TokenError
import com.apple.android.sdk.authentication.TokenProvider
import java.util.concurrent.CopyOnWriteArraySet

/** Compiled when Apple's MusicKit AARs are present in `android/musickit-sdk/`. */
internal object EngineFactory {
    fun create(context: Context): AppleMusicEngine = MusicKitEngine(context)
}

/**
 * Holds the tokens in memory for Apple's controller. Nothing here is written
 * to disk or logged.
 */
private class InMemoryTokenProvider : TokenProvider {
    @Volatile var developer: String = ""
    @Volatile var user: String = ""

    override fun getDeveloperToken(): String = developer
    override fun getUserToken(): String = user
}

/**
 * Apple's [MediaPlayerController] behind [AppleMusicEngine].
 *
 * Everything Apple's SDK does itself stays with it: decoding, DRM, audio
 * focus, the "audio becoming noisy" pause, wake and Wi-Fi locks (all present
 * in the SDK's controller). Mochy adds the MediaSession and notification in
 * [app.mochy.apple_music.media.PlaybackService].
 */
internal class MusicKitEngine(private val context: Context) : AppleMusicEngine, MediaPlayerController.Listener {

    private val main = Handler(Looper.getMainLooper())
    private val tokens = InMemoryTokenProvider()
    private val listeners = CopyOnWriteArraySet<EngineListener>()

    private var controller: MediaPlayerController? = null
    private var controllerDeveloperToken: String? = null
    private var preparing = false
    private var pendingSeekMs: Long? = null
    private var failed = false

    private val heartbeat = object : Runnable {
        override fun run() {
            emit()
            if (snapshot().status == "playing") main.postDelayed(this, HEARTBEAT_MS)
        }
    }

    override val sdkAvailable: Boolean get() = NativeLibraries.loaded

    override fun capabilities(): EngineCapabilities {
        val available = NativeLibraries.loaded
        return EngineCapabilities(
            sdkAvailable = available,
            queueInsertion = available && Probe.queueInsertion,
            queueEditing = available && Probe.queueEditing,
            // Apple's Android SDK has song (and uploaded-audio) item types and
            // album/playlist containers, but no station type.
            stationPlayback = false,
        )
    }

    // ---- Sign-in ------------------------------------------------------------

    override fun createAuthIntent(developerToken: String, startScreenMessage: String?): Intent {
        val builder = AuthenticationFactory.createAuthenticationManager(context)
            .createIntentBuilder(developerToken)
            .setHideStartScreen(startScreenMessage == null)
        if (startScreenMessage != null) builder.setStartScreenMessage(startScreenMessage)
        return builder.build()
    }

    override fun parseAuthResult(data: Intent?): AuthOutcome {
        if (data == null) return AuthOutcome.Failure(ErrorCodes.USER_CANCELLED, "Sign-in was cancelled.")
        val result = AuthenticationFactory.createAuthenticationManager(context).handleTokenResult(data)
        val token = result.musicUserToken
        if (!result.isError && !token.isNullOrBlank()) return AuthOutcome.Success(token)
        return when (result.error) {
            TokenError.USER_CANCELLED -> AuthOutcome.Failure(ErrorCodes.USER_CANCELLED, "Sign-in was cancelled.")
            TokenError.NO_SUBSCRIPTION -> AuthOutcome.Failure(ErrorCodes.NO_SUBSCRIPTION, "This Apple Account has no Apple Music subscription.")
            TokenError.SUBSCRIPTION_EXPIRED -> AuthOutcome.Failure(ErrorCodes.SUBSCRIPTION_EXPIRED, "The Apple Music subscription has expired.")
            TokenError.TOKEN_FETCH_ERROR -> AuthOutcome.Failure(ErrorCodes.TOKEN_FETCH_ERROR, "Apple couldn't issue an authorization. Try again.")
            else -> AuthOutcome.Failure(ErrorCodes.TOKEN_FETCH_ERROR, "Apple Music sign-in failed.")
        }
    }

    override fun setTokens(developerToken: String, musicUserToken: String) {
        tokens.developer = developerToken
        tokens.user = musicUserToken
    }

    override fun clearTokens() {
        tokens.developer = ""
        tokens.user = ""
        releaseController()
        emit()
    }

    // ---- Playback -------------------------------------------------------------

    /**
     * Apple's controller reads the developer token when it is created, so a
     * rotated token takes effect by recreating it, between queues only.
     */
    private fun requireController(forNewQueue: Boolean): MediaPlayerController {
        if (!NativeLibraries.loaded) {
            throw EngineException(ErrorCodes.SDK_UNAVAILABLE, "Apple's MusicKit native libraries couldn't load on this device.")
        }
        if (tokens.user.isBlank() || tokens.developer.isBlank()) {
            throw EngineException(ErrorCodes.NOT_AUTHORIZED, "Connect Apple Music to play.")
        }
        val existing = controller
        if (existing != null && (!forNewQueue || controllerDeveloperToken == tokens.developer)) return existing
        releaseController()
        return MediaPlayerControllerFactory.createLocalController(context, main, tokens).also {
            it.addListener(this)
            controller = it
            controllerDeveloperToken = tokens.developer
        }
    }

    private fun existingController(): MediaPlayerController =
        controller ?: throw EngineException(ErrorCodes.PLAYBACK_ERROR, "Nothing is playing.")

    private fun releaseController() {
        main.removeCallbacks(heartbeat)
        controller?.let {
            it.removeListener(this)
            it.release()
        }
        controller = null
        controllerDeveloperToken = null
        preparing = false
        pendingSeekMs = null
    }

    private fun songQueue(ids: List<String>, startIndex: Int): PlaybackQueueItemProvider =
        CatalogPlaybackQueueItemProvider.Builder()
            .items(MediaItemType.SONG, *ids.toTypedArray())
            .startItemIndex(startIndex)
            .build()

    override fun playSongs(ids: List<String>, startIndex: Int, startPositionMs: Long?, shuffle: Boolean, playWhenReady: Boolean) {
        if (ids.isEmpty()) throw EngineException(ErrorCodes.BAD_ARGUMENTS, "No songs to play.")
        val c = requireController(forNewQueue = true)
        failed = false
        preparing = true
        pendingSeekMs = startPositionMs?.takeIf { it > 0 }
        c.shuffleMode = if (shuffle) PlaybackShuffleMode.SHUFFLE_MODE_SONGS else PlaybackShuffleMode.SHUFFLE_MODE_OFF
        c.prepare(songQueue(ids, startIndex.coerceIn(0, ids.lastIndex)), playWhenReady)
        emit()
    }

    override fun play() {
        val c = requireController(forNewQueue = false)
        c.play()
    }

    override fun pause() {
        controller?.pause()
    }

    override fun stop() {
        controller?.stop()
        preparing = false
        emit()
    }

    override fun next() = existingController().skipToNextItem()

    override fun previous() = existingController().skipToPreviousItem()

    override fun seekTo(positionMs: Long) {
        existingController().seekToPosition(positionMs.coerceAtLeast(0))
        emit()
    }

    override fun setShuffle(enabled: Boolean) {
        existingController().shuffleMode =
            if (enabled) PlaybackShuffleMode.SHUFFLE_MODE_SONGS else PlaybackShuffleMode.SHUFFLE_MODE_OFF
    }

    override fun setRepeat(mode: String) {
        existingController().repeatMode = when (mode) {
            "one" -> PlaybackRepeatMode.REPEAT_MODE_ONE
            "all" -> PlaybackRepeatMode.REPEAT_MODE_ALL
            "off" -> PlaybackRepeatMode.REPEAT_MODE_OFF
            else -> throw EngineException(ErrorCodes.BAD_ARGUMENTS, "Unknown repeat mode.")
        }
    }

    // ---- Queue editing (guarded: see Probe) ------------------------------------

    override fun insertSongs(ids: List<String>, afterCurrent: Boolean) {
        if (ids.isEmpty()) return
        if (!Probe.queueInsertion) unsupported()
        val c = existingController()
        val allowed = SdkCall.orNull { if (afterCurrent) c.canPrependToPlaybackQueue() else c.canAppendToPlaybackQueue() } ?: true
        if (!allowed) unsupported()
        val type = if (afterCurrent) PlaybackQueueInsertionType.INSERTION_TYPE_AFTER_CURRENT_ITEM else PlaybackQueueInsertionType.INSERTION_TYPE_AT_END
        c.addQueueItems(songQueue(ids, 0), type)
    }

    override fun skipToIndex(index: Int) {
        val c = editableController()
        c.skipToQueueItemWithId(queueItemAt(c, index).playbackQueueId)
    }

    override fun removeAt(index: Int) {
        val c = editableController()
        c.removeQueueItemWithId(queueItemAt(c, index).playbackQueueId)
    }

    override fun moveItem(from: Int, to: Int) {
        if (from == to) return
        val c = editableController()
        val moving = queueItemAt(c, from)
        val target = queueItemAt(c, to)
        // Moving down lands after the target; moving up lands before it. Either
        // way the item ends at index [to].
        val where = if (to > from) PlaybackQueueMoveTargetType.MOVE_AFTER_TARGET else PlaybackQueueMoveTargetType.MOVE_BEFORE_TARGET
        c.moveQueueItemWithId(moving.playbackQueueId, target.playbackQueueId, where)
    }

    private fun editableController(): MediaPlayerController {
        if (!Probe.queueEditing) unsupported()
        val c = existingController()
        if (SdkCall.orNull { c.canEditPlaybackQueue() } == false) unsupported()
        return c
    }

    private fun queueItemAt(c: MediaPlayerController, index: Int): PlayerQueueItem =
        c.queueItems.getOrNull(index) ?: throw EngineException(ErrorCodes.BAD_ARGUMENTS, "That song is no longer in the queue.")

    private fun unsupported(): Nothing =
        throw EngineException(ErrorCodes.UNSUPPORTED, "Apple's MusicKit SDK in this build can't change the queue that way.")

    // ---- State ------------------------------------------------------------------

    override fun snapshot(): EngineSnapshot {
        val c = controller ?: return EngineSnapshot(status = if (failed) "error" else "idle")
        val state = c.playbackState
        val status = when {
            failed -> "error"
            state == PlaybackState.PLAYING -> "playing"
            state == PlaybackState.PAUSED -> "paused"
            preparing -> "loading"
            state == PlaybackState.STOPPED -> "stopped"
            else -> "idle"
        }
        val items = SdkCall.orNull { c.queueItems } ?: emptyList()
        val queue = items.map { it.toEntry() }
        val index = SdkCall.orNull { c.playbackQueueIndex } ?: -1
        val duration = c.duration.takeIf { it > 0 } ?: queue.getOrNull(index)?.durationMs
        return EngineSnapshot(
            status = status,
            buffering = c.isBuffering,
            positionMs = c.currentPosition.coerceAtLeast(0),
            durationMs = duration,
            index = index,
            shuffle = c.shuffleMode == PlaybackShuffleMode.SHUFFLE_MODE_SONGS,
            repeat = when (c.repeatMode) {
                PlaybackRepeatMode.REPEAT_MODE_ONE -> "one"
                PlaybackRepeatMode.REPEAT_MODE_ALL -> "all"
                else -> "off"
            },
            queue = queue,
            canSkipNext = SdkCall.orNull { c.canSkipToNextItem() } ?: true,
            canSkipPrevious = SdkCall.orNull { c.canSkipToPreviousItem() } ?: true,
            canSeek = SdkCall.orNull { c.canSeek() } ?: true,
        )
    }

    private fun PlayerQueueItem.toEntry(): QueueEntry {
        // Declared nullable on purpose: queue items can lose metadata at runtime.
        val media: PlayerMediaItem? = item
        return QueueEntry(
            id = media?.subscriptionStoreId.orEmpty(),
            title = media?.title,
            artist = media?.artistName,
            album = media?.albumTitle,
            durationMs = media?.duration?.takeIf { it > 0 },
            artworkUrl = media?.let { m -> SdkCall.orNull { m.getArtworkUrl(ARTWORK_PX, ARTWORK_PX) } },
        )
    }

    override fun addListener(listener: EngineListener) {
        listeners.add(listener)
    }

    override fun removeListener(listener: EngineListener) {
        listeners.remove(listener)
    }

    override fun release() {
        releaseController()
        listeners.clear()
    }

    private fun emit() {
        val s = snapshot()
        for (l in listeners) l.onState(s)
    }

    // ---- MediaPlayerController.Listener (called on [main]) ------------------------

    override fun onPlayerStateRestored(playerController: MediaPlayerController) = emit()

    override fun onPlaybackStateChanged(playerController: MediaPlayerController, previousState: Int, currentState: Int) {
        if (currentState == PlaybackState.PLAYING || currentState == PlaybackState.PAUSED) {
            preparing = false
            val seek = pendingSeekMs
            if (seek != null && (SdkCall.orNull { playerController.canSeek() } != false)) {
                pendingSeekMs = null
                playerController.seekToPosition(seek)
            }
        }
        main.removeCallbacks(heartbeat)
        if (currentState == PlaybackState.PLAYING) main.postDelayed(heartbeat, HEARTBEAT_MS)
        emit()
    }

    override fun onPlaybackStateUpdated(playerController: MediaPlayerController) = emit()

    override fun onBufferingStateChanged(playerController: MediaPlayerController, buffering: Boolean) = emit()

    override fun onCurrentItemChanged(playerController: MediaPlayerController, previousItem: PlayerQueueItem?, currentItem: PlayerQueueItem?) = emit()

    override fun onItemEnded(playerController: MediaPlayerController, queueItem: PlayerQueueItem, endPosition: Long) = Unit

    override fun onMetadataUpdated(playerController: MediaPlayerController, currentItem: PlayerQueueItem) = emit()

    override fun onPlaybackQueueChanged(playerController: MediaPlayerController, playbackQueueItems: List<PlayerQueueItem>) = emit()

    override fun onPlaybackQueueItemsAdded(playerController: MediaPlayerController, queueInsertionType: Int, containerType: Int, itemType: Int) = emit()

    override fun onPlaybackError(playerController: MediaPlayerController, error: MediaPlayerException) {
        preparing = false
        failed = true
        pendingSeekMs = null
        val message = when (error.type) {
            MediaPlayerException.TYPE_DRM -> "Apple Music couldn't authorize playback of this song."
            MediaPlayerException.TYPE_IO -> "Apple Music couldn't load this song. Check your connection."
            MediaPlayerException.TYPE_PLAYBACK_QUEUE -> "Apple Music couldn't play this queue."
            else -> "Apple Music couldn't play this song."
        }
        for (l in listeners) l.onError(ErrorCodes.PLAYBACK_ERROR, message)
        emit()
        failed = false
    }

    override fun onPlaybackRepeatModeChanged(playerController: MediaPlayerController, currentRepeatMode: Int) = emit()

    override fun onPlaybackShuffleModeChanged(playerController: MediaPlayerController, currentShuffleMode: Int) = emit()

    private companion object {
        const val HEARTBEAT_MS = 5_000L
        const val ARTWORK_PX = 600
    }
}

/** Apple's SDK ships `libc++_shared` and `libappleMusicSDK`; load them once. */
private object NativeLibraries {
    val loaded: Boolean by lazy {
        try {
            System.loadLibrary("c++_shared")
            System.loadLibrary("appleMusicSDK")
            true
        } catch (_: UnsatisfiedLinkError) {
            false
        } catch (_: SecurityException) {
            false
        }
    }
}

/**
 * Queue-editing methods were verified in the MediaPlayerController interface of
 * Apple's SDK, but the bundled SDK version may differ, so their presence is
 * checked before Dart is told they're available.
 */
private object Probe {
    private val controllerClass = MediaPlayerController::class.java

    private fun has(name: String, vararg params: Class<*>): Boolean =
        try {
            controllerClass.getMethod(name, *params)
            true
        } catch (_: NoSuchMethodException) {
            false
        } catch (_: LinkageError) {
            false
        }

    val queueInsertion: Boolean by lazy {
        has("addQueueItems", PlaybackQueueItemProvider::class.java, Int::class.javaPrimitiveType!!)
    }

    val queueEditing: Boolean by lazy {
        val long = Long::class.javaPrimitiveType!!
        has("getQueueItems") &&
            has("skipToQueueItemWithId", long) &&
            has("removeQueueItemWithId", long) &&
            has("moveQueueItemWithId", long, long, Int::class.javaPrimitiveType!!)
    }
}

/** Calls that may not exist in every SDK version answer null instead of crashing. */
private object SdkCall {
    inline fun <T> orNull(block: () -> T): T? =
        try {
            block()
        } catch (_: LinkageError) {
            null
        }
}
