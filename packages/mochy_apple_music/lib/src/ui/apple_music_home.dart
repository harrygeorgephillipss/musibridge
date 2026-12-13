import 'dart:ui';

import 'package:flutter/material.dart';

import 'player/mini_player.dart';
import 'screens/browse_screen.dart';
import 'screens/library_screen.dart';
import 'screens/listen_now_screen.dart';
import 'screens/radio_screen.dart';
import 'screens/search_screen.dart';
import 'theme/am_theme.dart';

enum AppleMusicTab { listenNow, browse, radio, search, library }

/// The Apple Music section of Mochy: five tabs (each with its own navigator,
/// so scroll position and back stacks survive tab switches), a persistent mini
/// player, and the full-screen player.
///
/// Push it from Mochy's own navigation, e.g. `Navigator.push(context,
/// AppleMusicHome.route())`, or embed it as a page in Mochy's shell.
class AppleMusicHome extends StatefulWidget {
  const AppleMusicHome({super.key, this.initialTab = AppleMusicTab.listenNow});

  final AppleMusicTab initialTab;

  static Route<void> route({AppleMusicTab initialTab = AppleMusicTab.listenNow}) =>
      MaterialPageRoute(builder: (_) => AppleMusicHome(initialTab: initialTab));

  /// Navigator of the visible tab, used by the full-screen player to open
  /// album / artist pages inside the module after it closes.
  static NavigatorState? currentTabNavigator() {
    final s = _AppleMusicHomeState._mounted;
    return s?._navigators[s._index].currentState;
  }

  @override
  State<AppleMusicHome> createState() => _AppleMusicHomeState();
}

class _AppleMusicHomeState extends State<AppleMusicHome> {
  static _AppleMusicHomeState? _mounted;

  @override
  void initState() {
    super.initState();
    _mounted = this;
  }

  @override
  void dispose() {
    if (identical(_mounted, this)) _mounted = null;
    super.dispose();
  }

  late int _index = widget.initialTab.index;
  final _navigators = List.generate(AppleMusicTab.values.length, (_) => GlobalKey<NavigatorState>());

  static const _tabs = [
    (icon: Icons.play_circle_outline_rounded, active: Icons.play_circle_rounded, label: 'Listen Now'),
    (icon: Icons.grid_view_outlined, active: Icons.grid_view_rounded, label: 'Browse'),
    (icon: Icons.radio_outlined, active: Icons.radio_rounded, label: 'Radio'),
    (icon: Icons.search_rounded, active: Icons.search_rounded, label: 'Search'),
    (icon: Icons.library_music_outlined, active: Icons.library_music_rounded, label: 'Library'),
  ];

  Widget _root(int i) => switch (AppleMusicTab.values[i]) {
        AppleMusicTab.listenNow => const ListenNowScreen(),
        AppleMusicTab.browse => const BrowseScreen(),
        AppleMusicTab.radio => const RadioScreen(),
        AppleMusicTab.search => const SearchScreen(),
        AppleMusicTab.library => const LibraryScreen(),
      };

  void _select(int i) {
    if (i == _index) {
      // Re-tapping a tab returns to its root, like the platform music apps.
      _navigators[i].currentState?.popUntil((r) => r.isFirst);
    } else {
      setState(() => _index = i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = _navigators[_index].currentState;
        if (nav != null && nav.canPop()) {
          nav.pop();
        } else if (_index != 0) {
          setState(() => _index = 0);
        } else {
          Navigator.of(context).maybePop();
        }
      },
      child: Scaffold(
        backgroundColor: t.background,
        extendBody: true,
        body: IndexedStack(
          index: _index,
          children: [
            for (var i = 0; i < _tabs.length; i++)
              HeroControllerScope(
                controller: MaterialApp.createMaterialHeroController(),
                child: Navigator(
                  key: _navigators[i],
                  onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _root(i)),
                ),
              ),
          ],
        ),
        bottomNavigationBar: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              color: t.background.withValues(alpha: t.isDark ? 0.78 : 0.86),
              padding: EdgeInsets.only(bottom: bottomInset),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const MiniPlayer(),
                Divider(height: 0.5, thickness: 0.5, color: t.separator),
                SizedBox(
                  height: 58,
                  child: Row(children: [
                    for (var i = 0; i < _tabs.length; i++)
                      Expanded(
                        child: Semantics(
                          selected: i == _index,
                          button: true,
                          label: _tabs[i].label,
                          child: InkResponse(
                            onTap: () => _select(i),
                            radius: 36,
                            child: ExcludeSemantics(
                              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                AnimatedSwitcher(
                                  duration: AmTheme.fast,
                                  child: Icon(
                                    i == _index ? _tabs[i].active : _tabs[i].icon,
                                    key: ValueKey(i == _index),
                                    size: 25,
                                    color: i == _index ? t.accent : t.textTertiary,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(_tabs[i].label,
                                    style: t.caption.copyWith(fontSize: 10.5, color: i == _index ? t.accent : t.textTertiary)),
                              ]),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom padding a tab's scroll view needs so content clears the mini player and tab bar.
double amBottomPadding(BuildContext context) => MediaQuery.paddingOf(context).bottom + 58 + 72 + 16;
