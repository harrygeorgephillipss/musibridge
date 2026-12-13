# Consumer rules for apps that bundle Apple's MusicKit SDK for Android.
# The SDK calls into its Java classes from native code and through reflection.
-keep class com.apple.android.music.** { *; }
-keep class com.apple.android.sdk.authentication.** { *; }
-dontwarn com.apple.android.music.**
-dontwarn com.apple.android.sdk.authentication.**
