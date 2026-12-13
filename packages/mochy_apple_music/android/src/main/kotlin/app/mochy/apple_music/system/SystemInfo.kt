package app.mochy.apple_music.system

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Uri

internal object NetworkInfo {
    /** True on mobile data, metered Wi-Fi or a hotspot, as Android reports it. */
    fun isActiveNetworkMetered(context: Context): Boolean =
        context.getSystemService(ConnectivityManager::class.java)?.isActiveNetworkMetered ?: false
}

/** The Apple Music Android app, which Apple's sign-in flow runs through. */
internal object AppleMusicApp {
    const val PACKAGE = "com.apple.android.music"

    /** Needs the `<queries>` entry in the plugin manifest on Android 11+. */
    fun isInstalled(context: Context): Boolean =
        try {
            context.packageManager.getPackageInfo(PACKAGE, 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }

    /** Opens Apple Music, or its Google Play listing when it isn't installed. */
    fun open(context: Context) {
        val launch = context.packageManager.getLaunchIntentForPackage(PACKAGE)
        val intents = listOfNotNull(
            launch,
            Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$PACKAGE")),
            Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$PACKAGE")),
        )
        for (intent in intents) {
            try {
                if (context !is android.app.Activity) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(intent)
                return
            } catch (_: ActivityNotFoundException) {
                // Try the next option.
            }
        }
        throw ActivityNotFoundException("No app can open Apple Music or Google Play.")
    }
}
