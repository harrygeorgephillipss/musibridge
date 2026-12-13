import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../native/apple_music_native.dart';
import '../theme/am_theme.dart';

/// Audio settings. Mochy's own settings change real behaviour; Apple-controlled
/// aspects are shown as information, never as controls that do nothing.
class AudioSettingsScreen extends StatefulWidget {
  const AudioSettingsScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const AudioSettingsScreen());

  @override
  State<AudioSettingsScreen> createState() => _AudioSettingsScreenState();
}

class _AudioSettingsScreenState extends State<AudioSettingsScreen> {
  Future<AudioOutputInfo?>? _output;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _output ??= AppleMusicScope.of(context).native.audioOutput().then<AudioOutputInfo?>((o) => o, onError: (Object _) => null);
  }

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final module = AppleMusicScope.of(context);
    final settings = module.settings;
    Widget section(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 26, AmTheme.gutter, 8),
          child: Text(title.toUpperCase(), style: t.eyebrow),
        );
    Widget info(String title, String body) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
          title: Text(title, style: t.body),
          subtitle: Text(body, style: t.footnote),
        );
    return Scaffold(
      backgroundColor: t.background,
      appBar: AppBar(backgroundColor: t.background, foregroundColor: t.accent, surfaceTintColor: Colors.transparent, title: Text('Audio', style: t.headline)),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(children: [
          section('Mochy settings'),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
            title: Text('Stream over Mobile Data', style: t.body),
            subtitle: Text('When off, Mochy won’t start Apple Music playback on a metered connection. Wi-Fi is always allowed.', style: t.footnote),
            value: settings.allowCellularStreaming,
            onChanged: settings.setAllowCellularStreaming,
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
            title: Text('Data Saver for Artwork', style: t.body),
            subtitle: Text('Loads album artwork at lower resolution.', style: t.footnote),
            value: settings.dataSaverArtwork,
            onChanged: settings.setDataSaverArtwork,
          ),
          section('Controlled by Apple'),
          info('Audio Quality',
              'Apple’s MusicKit SDK for Android chooses the stream and doesn’t let apps select or read it. Lossless and Hi-Res Lossless selection isn’t available to Mochy.'),
          info('Sound Check & Crossfade', 'Not offered by Apple’s Android SDK to other apps.'),
          info('Cellular & Download Quality in the Apple Music app', 'Settings inside the Apple Music app don’t apply to playback in Mochy.'),
          section('Output'),
          FutureBuilder<AudioOutputInfo?>(
            future: _output,
            builder: (context, snap) {
              final o = snap.data;
              if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(20), child: LinearProgressIndicator(minHeight: 2));
              if (o == null || o.devices.isEmpty) return info('Output', 'Not available on this device.');
              return Column(children: [
                for (final d in o.devices)
                  info(
                    switch (d.kind) {
                      'usb' => 'USB DAC${d.name.isEmpty ? '' : ' · ${d.name}'}',
                      'wired' => 'Wired headphones',
                      'bluetooth_a2dp' || 'bluetooth_le' => 'Bluetooth${d.name.isEmpty ? '' : ' · ${d.name}'}',
                      'speaker' => 'Phone speaker',
                      _ => d.name.isEmpty ? 'Audio output' : d.name,
                    },
                    [
                      if (d.sampleRates.isNotEmpty) 'Reports ${d.sampleRates.map((r) => '${r ~/ 1000}').join('/')} kHz',
                      if (d.isBluetooth) 'Audio is re-encoded by the Bluetooth codec',
                      if (d.isExternalDac) 'Bit-perfect output from Apple’s SDK can’t be confirmed',
                    ].join(' · '),
                  ),
                if (o.outputSampleRate != null) info('Android mixer rate', '${(o.outputSampleRate! / 1000).toStringAsFixed(1)} kHz'),
              ]);
            },
          ),
          const SizedBox(height: 40),
        ]),
      ),
    );
  }
}
