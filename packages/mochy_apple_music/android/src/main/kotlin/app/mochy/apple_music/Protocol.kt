package app.mochy.apple_music

/** Names shared with `lib/src/native/apple_music_native.dart`. Keep both in step. */
internal object Protocol {
    const val METHODS = "app.mochy/apple_music"
    const val EVENTS = "app.mochy/apple_music/events"
}

/** Error codes understood by `mapNativeError` on the Dart side. */
internal object ErrorCodes {
    const val USER_CANCELLED = "USER_CANCELLED"
    const val NO_SUBSCRIPTION = "NO_SUBSCRIPTION"
    const val SUBSCRIPTION_EXPIRED = "SUBSCRIPTION_EXPIRED"
    const val TOKEN_FETCH_ERROR = "TOKEN_FETCH_ERROR"
    const val SDK_UNAVAILABLE = "SDK_UNAVAILABLE"
    const val NOT_AUTHORIZED = "NOT_AUTHORIZED"
    const val UNSUPPORTED = "UNSUPPORTED"
    const val NO_ACTIVITY = "NO_ACTIVITY"
    const val BUSY = "BUSY"
    const val PLAYBACK_ERROR = "PLAYBACK_ERROR"
    const val BAD_ARGUMENTS = "BAD_ARGUMENTS"
}

/** Thrown by the engine; the plugin turns it into a Flutter error with [code]. */
internal class EngineException(val code: String, message: String) : Exception(message)
