import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../auth/apple_music_auth.dart';
import '../../data/errors.dart';
import '../../domain/models.dart';
import '../../native/apple_music_native.dart';
import '../theme/am_theme.dart';
import '../widgets/states.dart';

/// Explains and starts Apple's MusicKit sign-in. Covers subscription
/// eligibility, missing Apple Music app / SDK, and reconnection.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  static Route<void> route() => MaterialPageRoute(fullscreenDialog: true, builder: (_) => const ConnectScreen());

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  Future<NativeCapabilities?>? _caps;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _caps ??= AppleMusicScope.of(context).native.capabilities().then<NativeCapabilities?>((c) => c, onError: (Object _) => null);
  }

  Future<void> _connect() async {
    final auth = AppleMusicScope.of(context).auth;
    try {
      await auth.connect();
      if (mounted && auth.isConnected) Navigator.of(context).pop();
    } on AppleMusicException {
      // Shown from auth.lastError / subscription state below.
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final module = AppleMusicScope.of(context);
    return Scaffold(
      backgroundColor: t.background,
      appBar: AppBar(backgroundColor: t.background, foregroundColor: t.accent, surfaceTintColor: Colors.transparent, elevation: 0),
      body: ListenableBuilder(
        listenable: module.auth,
        builder: (context, _) {
          final auth = module.auth;
          final sub = auth.subscription;
          if (sub == AppleSubscriptionState.noSubscription || sub == AppleSubscriptionState.expired) {
            return _SubscriptionView(expired: sub == AppleSubscriptionState.expired, onRetry: _connect, module: module);
          }
          final busy = auth.connection == AppleMusicConnection.connecting;
          final error = auth.lastError;
          return SafeArea(
            child: ListView(padding: const EdgeInsets.fromLTRB(28, 8, 28, 28), children: [
              Container(
                width: 96,
                height: 96,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: LinearGradient(colors: [t.accent, t.accent.darken(0.2)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                ),
                child: Icon(Icons.music_note_rounded, size: 54, color: t.onAccent),
              ),
              const SizedBox(height: 28),
              Text(
                auth.connection == AppleMusicConnection.reconnectRequired ? 'Reconnect Apple Music' : 'Connect Apple Music',
                style: t.largeTitle,
              ),
              const SizedBox(height: 12),
              Text('Play over 100 million songs, your library and playlists right inside Mochy.', style: t.body.copyWith(color: t.textSecondary)),
              const SizedBox(height: 28),
              _point(t, Icons.lock_outline_rounded, 'Apple handles sign-in',
                  'You sign in with Apple, not Mochy. Mochy never sees your Apple Account password.'),
              _point(t, Icons.workspace_premium_outlined, 'Subscription required', 'Full-length playback needs an active Apple Music subscription.'),
              _point(t, Icons.phone_android_rounded, 'Uses the Apple Music app',
                  'Apple’s sign-in on Android goes through the Apple Music app. Install it from Google Play if prompted.'),
              FutureBuilder<NativeCapabilities?>(
                future: _caps,
                builder: (context, snap) {
                  final caps = snap.data;
                  if (caps == null) return const SizedBox.shrink();
                  if (!caps.sdkAvailable) {
                    return _warning(t, 'This build of Mochy doesn’t include Apple’s MusicKit SDK, so sign-in and playback aren’t available. '
                        'Browsing the catalogue still works.');
                  }
                  if (caps.appleMusicAppInstalled == false) {
                    return Column(children: [
                      _warning(t, 'Install the Apple Music app from Google Play first. Apple’s sign-in on Android runs inside it.'),
                      const SizedBox(height: 8),
                      PillButton(
                        label: 'Get Apple Music',
                        icon: Icons.open_in_new_rounded,
                        filled: false,
                        expand: true,
                        onPressed: () async {
                          try {
                            await module.native.openAppleMusicApp();
                          } on AppleMusicException catch (e) {
                            if (context.mounted) showAmSnack(context, e.message);
                          }
                        },
                      ),
                    ]);
                  }
                  return const SizedBox.shrink();
                },
              ),
              if (error != null) _warning(t, error.message),
              const SizedBox(height: 24),
              busy
                  ? const Center(child: CircularProgressIndicator())
                  : PillButton(label: 'Continue with Apple Music', expand: true, onPressed: _connect),
              const SizedBox(height: 12),
              Text('Apple Music is a trademark of Apple Inc.', textAlign: TextAlign.center, style: t.caption),
            ]),
          );
        },
      ),
    );
  }

  Widget _point(AmTheme t, IconData icon, String title, String body) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: t.accent, size: 26),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: t.headline),
              const SizedBox(height: 2),
              Text(body, style: t.subhead),
            ]),
          ),
        ]),
      );

  Widget _warning(AmTheme t, String text) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(AmTheme.radiusCard)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline_rounded, color: t.textSecondary, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: t.footnote)),
        ]),
      );
}

/// Subscription eligibility: shown when Apple reports no or an expired subscription.
class _SubscriptionView extends StatelessWidget {
  const _SubscriptionView({required this.expired, required this.onRetry, required this.module});

  final bool expired;
  final VoidCallback onRetry;
  final AppleMusicModule module;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(28), children: [
        Icon(Icons.workspace_premium_rounded, size: 64, color: t.accent),
        const SizedBox(height: 20),
        Text(expired ? 'Your subscription has ended' : 'Apple Music subscription needed', style: t.title1),
        const SizedBox(height: 10),
        Text(
          expired
              ? 'Apple reports that the Apple Music subscription on this Apple Account has expired. Renew it in the Apple Music app, then try again.'
              : 'Apple reports that this Apple Account doesn’t have an Apple Music subscription. Subscribe in the Apple Music app, then try again.',
          style: t.body.copyWith(color: t.textSecondary),
        ),
        const SizedBox(height: 28),
        PillButton(
          label: 'Open Apple Music',
          icon: Icons.open_in_new_rounded,
          expand: true,
          onPressed: () async {
            try {
              await module.native.openAppleMusicApp();
            } on AppleMusicException catch (e) {
              if (context.mounted) showAmSnack(context, e.message);
            }
          },
        ),
        const SizedBox(height: 12),
        PillButton(label: 'Try Again', filled: false, expand: true, onPressed: onRetry),
        const SizedBox(height: 18),
        Text('You can keep browsing the Apple Music catalogue in Mochy without a subscription.', textAlign: TextAlign.center, style: t.footnote),
      ]),
    );
  }
}
