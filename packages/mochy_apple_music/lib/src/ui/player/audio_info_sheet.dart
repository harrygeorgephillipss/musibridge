import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../domain/models.dart';
import '../../engine/playback_models.dart';
import '../../native/apple_music_native.dart';
import '../theme/am_theme.dart';

Future<void> showAudioInfoSheet(BuildContext context, MochyTrack track) => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF16161A),
      builder: (_) => Theme(
        data: ThemeData(brightness: Brightness.dark, colorScheme: Theme.of(context).colorScheme),
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.62,
          maxChildSize: 0.92,
          builder: (context, controller) => AudioInfoPanel(track: track, controller: controller),
        ),
      ),
    );

/// Shows only facts Mochy can verify:
///  * formats Apple's catalogue lists for the song (`audioVariants`);
///  * the output devices and mixer rate Android reports;
///  * what Apple's Android SDK does *not* report (the stream it decodes).
class AudioInfoPanel extends StatefulWidget {
  const AudioInfoPanel({super.key, required this.track, this.controller});

  final MochyTrack track;
  final ScrollController? controller;

  @override
  State<AudioInfoPanel> createState() => _AudioInfoPanelState();
}

class _AudioInfoPanelState extends State<AudioInfoPanel> {
  late final Future<List<String>> _variants = _loadVariants();
  late final Future<AudioOutputInfo?> _output = _loadOutput();

  Future<List<String>> _loadVariants() async {
    final src = widget.track.source;
    if (src is AppleTrack && src.audioVariants.isNotEmpty) return src.audioVariants;
    try {
      return (await AppleMusicScope.of(context).repository.song(widget.track.id)).audioVariants;
    } catch (_) {
      return const [];
    }
  }

  Future<AudioOutputInfo?> _loadOutput() async {
    try {
      return await AppleMusicScope.of(context).native.audioOutput();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    const h = TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700);
    const body = TextStyle(color: Colors.white70, fontSize: 14, height: 1.4);
    const note = TextStyle(color: Colors.white38, fontSize: 12, height: 1.4);
    return ListView(controller: widget.controller, padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 0, AmTheme.gutter, 40), children: [
      const Text('Audio', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
      const SizedBox(height: 18),
      const Text('Playback engine', style: h),
      const SizedBox(height: 6),
      const Text(
        'Apple Music songs are streamed and decoded by Apple’s official MusicKit SDK for Android. '
        'Apple chooses the stream; the SDK does not tell apps which codec, bitrate or resolution is playing, '
        'so Mochy does not display one.',
        style: body,
      ),
      const SizedBox(height: 22),
      const Text('Available from Apple in', style: h),
      const SizedBox(height: 8),
      FutureBuilder<List<String>>(
        future: _variants,
        builder: (context, snap) {
          if (!snap.hasData) return const LinearProgressIndicator(minHeight: 2);
          final labels = [for (final v in snap.data!) ?audioVariantLabel(v)];
          if (labels.isEmpty) return const Text('Apple didn’t list formats for this song.', style: body);
          return Wrap(spacing: 8, runSpacing: 8, children: [for (final l in labels) _Badge(l)]);
        },
      ),
      const SizedBox(height: 6),
      const Text(
        'This is Apple’s catalogue information for the song. Lossless (up to 24-bit/48 kHz) and Hi-Res Lossless '
        '(up to 24-bit/192 kHz) are Apple’s published tiers; Apple’s Android SDK offers apps no way to select or confirm them.',
        style: note,
      ),
      const SizedBox(height: 22),
      const Text('Output', style: h),
      const SizedBox(height: 8),
      FutureBuilder<AudioOutputInfo?>(
        future: _output,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LinearProgressIndicator(minHeight: 2);
          final info = snap.data;
          if (info == null || info.devices.isEmpty) return const Text('Output information isn’t available on this device.', style: body);
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final d in info.devices) _DeviceTile(device: d),
            if (info.outputSampleRate != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Android mixer rate: ${(info.outputSampleRate! / 1000).toStringAsFixed(1)} kHz', style: body),
              ),
            const SizedBox(height: 8),
            if (info.devices.any((d) => d.isBluetooth))
              const Text(
                'Bluetooth headphones receive audio re-encoded by the Bluetooth codec, so lossless audio can’t reach them unchanged.',
                style: note,
              ),
            if (info.devices.any((d) => d.isExternalDac))
              const Text(
                'A USB DAC is connected. The rates above are what the DAC reports to Android; Mochy can’t confirm whether '
                'Apple’s SDK sends it bit-perfect audio.',
                style: note,
              ),
          ]);
        },
      ),
    ]);
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(6)),
        child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
      );
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.device});
  final AudioOutputDevice device;

  @override
  Widget build(BuildContext context) {
    final icon = switch (device.kind) {
      'usb' => Icons.usb_rounded,
      'wired' => Icons.headphones_rounded,
      'bluetooth_a2dp' || 'bluetooth_le' => Icons.bluetooth_audio_rounded,
      'hdmi' => Icons.tv_rounded,
      _ => Icons.speaker_rounded,
    };
    final kind = switch (device.kind) {
      'usb' => 'USB audio (DAC)',
      'wired' => 'Wired headphones',
      'bluetooth_a2dp' => 'Bluetooth',
      'bluetooth_le' => 'Bluetooth LE Audio',
      'hdmi' => 'HDMI',
      'speaker' => 'Phone speaker',
      _ => 'Audio output',
    };
    final rates = device.sampleRates.isEmpty
        ? null
        : device.sampleRates.map((r) => (r / 1000).toStringAsFixed(r % 1000 == 0 ? 0 : 1)).join(' / ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: Colors.white70),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(device.name.isEmpty ? kind : '${device.name} · $kind', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            if (rates != null) Text('Supported rates: $rates kHz', style: const TextStyle(color: Colors.white54, fontSize: 13)),
            if (device.channelCounts.isNotEmpty)
              Text('Channels: ${device.channelCounts.join(', ')}', style: const TextStyle(color: Colors.white54, fontSize: 13)),
          ]),
        ),
      ]),
    );
  }
}
