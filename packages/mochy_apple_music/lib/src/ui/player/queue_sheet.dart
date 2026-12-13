import 'package:flutter/material.dart' hide RepeatMode;

import '../../apple_music_module.dart';
import '../../engine/music_provider.dart';
import '../../engine/playback_models.dart';
import '../theme/am_theme.dart';
import '../widgets/artwork.dart';
import '../widgets/rows.dart';
import '../widgets/states.dart';

Future<void> showQueueSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF16161A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (context, controller) => Theme(
          data: ThemeData(brightness: Brightness.dark, colorScheme: Theme.of(context).colorScheme),
          child: _QueueView(controller: controller),
        ),
      ),
    );

/// Playing Now + Up Next, with reorder, swipe-to-remove, tap-to-jump, and the
/// provider's own caveats shown underneath. Controls the provider does not
/// support are not shown.
class _QueueView extends StatelessWidget {
  const _QueueView({required this.controller});

  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final player = AppleMusicScope.of(context).player;
    final t = AmTheme.of(context);
    return PlayerBuilder(builder: (context, s) {
      final caps = player.capabilities;
      final current = s.current;
      final upNext = s.upNext;

      Future<void> run(Future<void> Function() f) async {
        try {
          await f();
        } on UnsupportedPlaybackOperation catch (e) {
          if (context.mounted) showAmSnack(context, e.message);
        } catch (e) {
          if (context.mounted) showAmSnack(context, 'Couldn’t update the queue.');
        }
      }

      return CustomScrollView(controller: controller, slivers: [
        SliverToBoxAdapter(
          child: Column(children: [
            const SizedBox(height: 10),
            Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(3))),
            const SizedBox(height: 14),
          ]),
        ),
        if (current != null) ...[
          SliverToBoxAdapter(child: _heading(t, 'Playing Now')),
          SliverToBoxAdapter(child: _QueueRow(track: current, highlight: true, playing: s.isPlaying)),
        ],
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 20, 8, 4),
            child: Row(children: [
              Expanded(child: Text('Up Next', style: t.title3.copyWith(color: Colors.white))),
              if (caps.canShuffle)
                _Chip(icon: Icons.shuffle_rounded, label: 'Shuffle', on: s.shuffle, onTap: () => run(() => player.setShuffle(!s.shuffle))),
              if (caps.canRepeat)
                _Chip(
                  icon: s.repeat == RepeatMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                  label: 'Repeat',
                  on: s.repeat != RepeatMode.off,
                  onTap: () => run(player.cycleRepeat),
                ),
              if (caps.canClearUpNext && upNext.isNotEmpty)
                TextButton(onPressed: () => run(player.clearUpNext), child: const Text('Clear')),
            ]),
          ),
        ),
        if (upNext.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('Nothing up next. Use Play Next or Add to Queue on any song.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
            ),
          )
        else
          SliverReorderableList(
            itemCount: upNext.length,
            onReorder: (from, to) {
              if (!caps.canReorder) return;
              final base = s.index + 1;
              final target = to > from ? to - 1 : to;
              run(() => player.move(base + from, base + target));
            },
            itemBuilder: (context, i) {
              final track = upNext[i];
              final queueIndex = s.index + 1 + i;
              Widget row = _QueueRow(
                track: track,
                onTap: caps.canSkipToIndex ? () => run(() => player.skipTo(queueIndex)) : null,
                trailing: caps.canReorder
                    ? ReorderableDragStartListener(
                        index: i,
                        child: const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.drag_handle_rounded, color: Colors.white38)),
                      )
                    : null,
              );
              if (caps.canRemove) {
                row = Dismissible(
                  key: ValueKey('q-$queueIndex-${track.id}'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    color: const Color(0xFFB3261E),
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 24),
                    child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
                  ),
                  onDismissed: (_) => run(() => player.removeAt(queueIndex)),
                  child: row,
                );
              }
              return KeyedSubtree(key: ValueKey('k-$queueIndex-${track.id}'), child: row);
            },
          ),
        if (caps.notes.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 16, AmTheme.gutter, 32),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final n in caps.notes)
                  Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(n, style: const TextStyle(color: Colors.white38, fontSize: 12))),
              ]),
            ),
          ),
      ]);
    });
  }

  Widget _heading(AmTheme t, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 4, AmTheme.gutter, 4),
        child: Text(title, style: t.title3.copyWith(color: Colors.white)),
      );
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({required this.track, this.onTap, this.trailing, this.highlight = false, this.playing = false});

  final MochyTrack track;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool highlight;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 6, 4, 6),
        child: Row(children: [
          Stack(alignment: Alignment.center, children: [
            ArtworkImage(mochyArtwork: track.artwork, size: 46, radius: AmTheme.radiusSmall),
            if (highlight) NowPlayingBars(playing: playing, color: Colors.white),
          ]),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 13)),
            ]),
          ),
          ?trailing,
        ]),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.on, required this.onTap});

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: on,
      label: label,
      child: Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Material(
          color: on ? Colors.white : Colors.white12,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(7), child: Icon(icon, size: 20, color: on ? Colors.black87 : Colors.white70)),
          ),
        ),
      ),
    );
  }
}
