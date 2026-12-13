package app.mochy.mochy_apple_music

import io.flutter.embedding.engine.plugins.FlutterPlugin

/** MochyAppleMusicPlugin */
class MochyAppleMusicPlugin :
    FlutterPlugin,
    MochyAppleMusicPluginApi {
    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        MochyAppleMusicPluginApi.setUp(flutterPluginBinding.binaryMessenger, this)
    }

    override fun getPlatformVersion(): String = "Android ${android.os.Build.VERSION.RELEASE}"

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        MochyAppleMusicPluginApi.setUp(binding.binaryMessenger, null)
    }
}
