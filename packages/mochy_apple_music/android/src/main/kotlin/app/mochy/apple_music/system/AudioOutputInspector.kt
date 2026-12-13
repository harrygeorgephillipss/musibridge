package app.mochy.apple_music.system

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.os.Build

/**
 * Reports what Android says about the audio output. Nothing here describes the
 * stream Apple's SDK is decoding: Apple's Android SDK doesn't expose that.
 */
internal object AudioOutputInspector {

    fun info(context: Context): Map<String, Any?> {
        val audio = context.getSystemService(AudioManager::class.java)
        val devices = routedDevices(audio) ?: audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
            .filter { it.isSink && it.type != AudioDeviceInfo.TYPE_BUILTIN_EARPIECE && it.type != AudioDeviceInfo.TYPE_TELEPHONY }
        return mapOf(
            "devices" to devices.map(::describe),
            "routed" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU),
            "outputSampleRate" to audio.getProperty(AudioManager.PROPERTY_OUTPUT_SAMPLE_RATE)?.toIntOrNull(),
            "outputFramesPerBuffer" to audio.getProperty(AudioManager.PROPERTY_OUTPUT_FRAMES_PER_BUFFER)?.toIntOrNull(),
        )
    }

    /** Android 13+ can say which device(s) media playback is routed to right now. */
    private fun routedDevices(audio: AudioManager): List<AudioDeviceInfo>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return null
        val media = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
            .build()
        return audio.getAudioDevicesForAttributes(media).ifEmpty { null }
    }

    private fun describe(d: AudioDeviceInfo): Map<String, Any?> = mapOf(
        "kind" to kind(d.type),
        "name" to d.productName?.toString().orEmpty(),
        "sampleRates" to d.sampleRates.toList(),
        "channelCounts" to d.channelCounts.toList(),
        "encodings" to d.encodings.map(::encodingName),
    )

    private fun kind(type: Int): String = when (type) {
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> "speaker"
        AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_LINE_ANALOG -> "wired"
        AudioDeviceInfo.TYPE_USB_DEVICE, AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_USB_ACCESSORY -> "usb"
        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP -> "bluetooth_a2dp"
        AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_BLE_SPEAKER, AudioDeviceInfo.TYPE_BLE_BROADCAST -> "bluetooth_le"
        AudioDeviceInfo.TYPE_HDMI, AudioDeviceInfo.TYPE_HDMI_ARC, AudioDeviceInfo.TYPE_HDMI_EARC -> "hdmi"
        else -> "other"
    }

    private fun encodingName(encoding: Int): String = when (encoding) {
        AudioFormat.ENCODING_PCM_16BIT -> "pcm_16"
        AudioFormat.ENCODING_PCM_8BIT -> "pcm_8"
        AudioFormat.ENCODING_PCM_FLOAT -> "pcm_float"
        AudioFormat.ENCODING_PCM_24BIT_PACKED -> "pcm_24"
        AudioFormat.ENCODING_PCM_32BIT -> "pcm_32"
        else -> "encoding_$encoding"
    }
}
