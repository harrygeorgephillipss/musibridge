package app.mochy.apple_music

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import app.mochy.apple_music.engine.AppleMusicEngine
import app.mochy.apple_music.engine.AuthOutcome
import app.mochy.apple_music.engine.EngineHolder
import app.mochy.apple_music.engine.EngineListener
import app.mochy.apple_music.engine.EngineSnapshot
import app.mochy.apple_music.media.PlaybackService
import app.mochy.apple_music.system.AppleMusicApp
import app.mochy.apple_music.system.AudioOutputInspector
import app.mochy.apple_music.system.NetworkInfo
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/**
 * Bridges `lib/src/native/apple_music_native.dart` to Apple's MusicKit SDK for
 * Android. Tokens pass through in memory only and are never logged.
 */
class MochyAppleMusicPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware,
    PluginRegistry.ActivityResultListener {

    private lateinit var context: Context
    private var methods: MethodChannel? = null
    private var events: EventChannel? = null
    private var sink: EventChannel.EventSink? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var pendingAuth: MethodChannel.Result? = null

    private val engine: AppleMusicEngine by lazy { EngineHolder.get(context) }

    private val engineListener = object : EngineListener {
        override fun onState(snapshot: EngineSnapshot) {
            sink?.success(snapshot.toMap())
        }

        override fun onError(code: String, message: String) {
            sink?.success(mapOf("event" to "error", "code" to code, "message" to message))
        }
    }

    // ---- FlutterPlugin ---------------------------------------------------------------

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        methods = MethodChannel(binding.binaryMessenger, Protocol.METHODS).also { it.setMethodCallHandler(this) }
        events = EventChannel(binding.binaryMessenger, Protocol.EVENTS).also { it.setStreamHandler(this) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methods?.setMethodCallHandler(null)
        events?.setStreamHandler(null)
        methods = null
        events = null
        // Playback continues in PlaybackService; the engine outlives this Flutter engine.
        EngineHolder.peek()?.removeListener(engineListener)
        sink = null
    }

    // ---- EventChannel ----------------------------------------------------------------

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        engine.addListener(engineListener)
        events.success(engine.snapshot().toMap())
    }

    override fun onCancel(arguments: Any?) {
        engine.removeListener(engineListener)
        sink = null
    }

    // ---- ActivityAware -----------------------------------------------------------------

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != AUTH_REQUEST_CODE) return false
        val result = pendingAuth ?: return true
        pendingAuth = null
        val outcome = try {
            // A cancelled flow may return no data at all.
            if (resultCode == Activity.RESULT_CANCELED && data == null) {
                AuthOutcome.Failure(ErrorCodes.USER_CANCELLED, "Sign-in was cancelled.")
            } else {
                engine.parseAuthResult(data)
            }
        } catch (e: EngineException) {
            AuthOutcome.Failure(e.code, e.message.orEmpty())
        } catch (_: LinkageError) {
            AuthOutcome.Failure(ErrorCodes.SDK_UNAVAILABLE, "Apple's MusicKit SDK isn't available in this build.")
        }
        when (outcome) {
            is AuthOutcome.Success -> result.success(outcome.musicUserToken)
            is AuthOutcome.Failure -> result.error(outcome.code, outcome.message, null)
        }
        return true
    }

    // ---- Methods -------------------------------------------------------------------------

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            handle(call, result)
        } catch (e: EngineException) {
            result.error(e.code, e.message, null)
        } catch (e: IllegalArgumentException) {
            result.error(ErrorCodes.BAD_ARGUMENTS, e.message, null)
        } catch (_: LinkageError) {
            // A class or method missing from the bundled SDK version.
            result.error(ErrorCodes.SDK_UNAVAILABLE, "Apple's MusicKit SDK in this build doesn't support that.", null)
        } catch (e: IllegalStateException) {
            result.error(ErrorCodes.PLAYBACK_ERROR, e.message, null)
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getCapabilities" -> {
                val caps = engine.capabilities()
                result.success(
                    mapOf(
                        "sdkAvailable" to caps.sdkAvailable,
                        "queueInsertion" to caps.queueInsertion,
                        "queueEditing" to caps.queueEditing,
                        "stationPlayback" to caps.stationPlayback,
                        "appleMusicAppInstalled" to AppleMusicApp.isInstalled(context),
                    ),
                )
            }
            "authorize" -> authorize(call, result)
            "setTokens" -> {
                engine.setTokens(call.string("developerToken"), call.string("musicUserToken"))
                result.success(null)
            }
            "clearTokens" -> {
                engine.clearTokens()
                result.success(null)
            }
            "playSongs" -> {
                val ids = call.argument<List<Any?>>("ids")?.mapNotNull { it?.toString() }.orEmpty()
                val playWhenReady = call.argument<Boolean>("playWhenReady") ?: true
                engine.playSongs(
                    ids = ids,
                    startIndex = call.argument<Number>("startIndex")?.toInt() ?: 0,
                    startPositionMs = call.argument<Number>("startPositionMs")?.toLong(),
                    shuffle = call.argument<Boolean>("shuffle") ?: false,
                    playWhenReady = playWhenReady,
                )
                if (playWhenReady) PlaybackService.start(context)
                result.success(null)
            }
            "playStation" -> throw EngineException(ErrorCodes.UNSUPPORTED, "Apple's MusicKit SDK for Android can't play radio stations.")
            "play" -> {
                engine.play()
                PlaybackService.start(context)
                result.success(null)
            }
            "pause" -> done(result) { engine.pause() }
            "stop" -> done(result) { engine.stop() }
            "next" -> done(result) { engine.next() }
            "previous" -> done(result) { engine.previous() }
            "seekTo" -> done(result) { engine.seekTo(call.number("positionMs").toLong()) }
            "setShuffle" -> done(result) { engine.setShuffle(call.argument<Boolean>("enabled") == true) }
            "setRepeat" -> done(result) { engine.setRepeat(call.string("mode")) }
            "insertSongs" -> done(result) {
                val ids = call.argument<List<Any?>>("ids")?.mapNotNull { it?.toString() }.orEmpty()
                engine.insertSongs(ids, afterCurrent = call.argument<Boolean>("afterCurrent") == true)
            }
            "skipToIndex" -> done(result) { engine.skipToIndex(call.number("index").toInt()) }
            "removeAt" -> done(result) { engine.removeAt(call.number("index").toInt()) }
            "moveItem" -> done(result) { engine.moveItem(call.number("from").toInt(), call.number("to").toInt()) }
            "getState" -> result.success(engine.snapshot().toMap())
            "getAudioOutput" -> result.success(AudioOutputInspector.info(context))
            "isActiveNetworkMetered" -> result.success(NetworkInfo.isActiveNetworkMetered(context))
            "openAppleMusicApp" -> {
                try {
                    AppleMusicApp.open(activityBinding?.activity ?: context)
                    result.success(null)
                } catch (_: ActivityNotFoundException) {
                    result.error(ErrorCodes.UNSUPPORTED, "No app on this device can open Apple Music or Google Play.", null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun authorize(call: MethodCall, result: MethodChannel.Result) {
        if (pendingAuth != null) {
            result.error(ErrorCodes.BUSY, "Apple Music sign-in is already open.", null)
            return
        }
        val activity = activityBinding?.activity
        if (activity == null) {
            result.error(ErrorCodes.NO_ACTIVITY, "Apple Music sign-in needs Mochy to be in the foreground.", null)
            return
        }
        val intent = engine.createAuthIntent(call.string("developerToken"), call.argument<String>("startScreenMessage"))
        pendingAuth = result
        try {
            activity.startActivityForResult(intent, AUTH_REQUEST_CODE)
        } catch (_: ActivityNotFoundException) {
            pendingAuth = null
            result.error(ErrorCodes.UNSUPPORTED, "Install the Apple Music app from Google Play to sign in.", null)
        }
    }

    private inline fun done(result: MethodChannel.Result, block: () -> Unit) {
        block()
        result.success(null)
    }

    private fun MethodCall.string(key: String): String =
        argument<String>(key)?.takeIf { it.isNotEmpty() } ?: throw IllegalArgumentException("Missing $key.")

    private fun MethodCall.number(key: String): Number =
        argument<Number>(key) ?: throw IllegalArgumentException("Missing $key.")

    private companion object {
        /** Arbitrary; only needs to be unique among the host app's activity requests. */
        const val AUTH_REQUEST_CODE = 0x4D41
    }
}
