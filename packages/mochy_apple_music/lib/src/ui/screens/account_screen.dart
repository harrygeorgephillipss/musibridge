import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../auth/apple_music_auth.dart';
import '../../domain/models.dart';
import '../theme/am_theme.dart';
import '../widgets/states.dart';
import 'audio_settings_screen.dart';
import 'connect_screen.dart';

/// Apple Music account: connection, storefront, subscription, settings, disconnect.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const AccountScreen());

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final module = AppleMusicScope.of(context);
    return Scaffold(
      backgroundColor: t.background,
      appBar: AppBar(
        backgroundColor: t.background,
        foregroundColor: t.accent,
        surfaceTintColor: Colors.transparent,
        title: Text('Apple Music', style: t.headline),
      ),
      body: ListenableBuilder(
        listenable: module.auth,
        builder: (context, _) {
          final auth = module.auth;
          final status = switch (auth.connection) {
            AppleMusicConnection.connected => 'Connected',
            AppleMusicConnection.reconnectRequired => 'Needs reconnecting',
            AppleMusicConnection.connecting => 'Connecting…',
            AppleMusicConnection.checking => 'Checking…',
            AppleMusicConnection.disconnected => 'Not connected',
          };
          final subscription = switch (auth.subscription) {
            AppleSubscriptionState.active => 'Active',
            AppleSubscriptionState.noSubscription => 'No subscription',
            AppleSubscriptionState.expired => 'Expired',
            AppleSubscriptionState.unknown => 'Unknown',
          };
          return ListView(children: [
            _section(t, 'Account'),
            _row(t, 'Status', status),
            _row(t, 'Subscription', subscription),
            _row(t, 'Region', auth.storefront.toUpperCase()),
            if (auth.connection != AppleMusicConnection.connected)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
                title: Text(auth.connection == AppleMusicConnection.reconnectRequired ? 'Reconnect Apple Music' : 'Connect Apple Music',
                    style: t.body.copyWith(color: t.accent)),
                onTap: () => Navigator.of(context).push(ConnectScreen.route()),
              ),
            _section(t, 'Playback'),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
              title: Text('Audio', style: t.body),
              trailing: Icon(Icons.chevron_right_rounded, color: t.textTertiary),
              onTap: () => Navigator.of(context).push(AudioSettingsScreen.route()),
            ),
            if (auth.connection != AppleMusicConnection.disconnected) ...[
              _section(t, 'Privacy'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
                child: Text(
                  'Mochy keeps your Apple Music authorization encrypted on this device only. Disconnecting deletes it here. '
                  'To revoke Mochy’s access everywhere, remove it from your Apple Account settings.',
                  style: t.footnote,
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
                title: Text('Disconnect Apple Music', style: t.body.copyWith(color: Theme.of(context).colorScheme.error)),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Disconnect Apple Music?'),
                      content: const Text('Apple Music playback stops and your library won’t appear in Mochy until you connect again.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Disconnect')),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await auth.disconnect();
                    if (context.mounted) showAmSnack(context, 'Apple Music disconnected');
                  }
                },
              ),
            ],
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
              child: Text('Music, artwork and metadata provided by Apple Music. Apple Music is a trademark of Apple Inc.', style: t.caption),
            ),
            const SizedBox(height: 40),
          ]);
        },
      ),
    );
  }

  Widget _section(AmTheme t, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 26, AmTheme.gutter, 8),
        child: Text(title.toUpperCase(), style: t.eyebrow),
      );

  Widget _row(AmTheme t, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter, vertical: 10),
        child: Row(children: [Expanded(child: Text(label, style: t.body)), Text(value, style: t.body.copyWith(color: t.textSecondary))]),
      );
}
