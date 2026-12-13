import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../theme/am_theme.dart';
import '../widgets/actions.dart';
import '../widgets/page.dart';
import '../widgets/rows.dart';
import '../widgets/states.dart';

/// "See All" for a shelf: songs as rows, everything else as a grid.
class ResourceListScreen extends StatelessWidget {
  const ResourceListScreen({super.key, required this.title, required this.items});

  final String title;
  final List<AppleResource> items;

  static Route<void> route(String title, List<AppleResource> items) =>
      MaterialPageRoute(builder: (_) => ResourceListScreen(title: title, items: items));

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom + 150;
    if (items.isEmpty) {
      return AmScaffold(title: title, body: const MessageView(icon: Icons.music_off_rounded, title: 'Nothing here'));
    }
    final tracks = items.whereType<AppleTrack>().toList();
    if (tracks.length == items.length) {
      return AmScaffold(
        title: title,
        body: ListView.builder(
          padding: EdgeInsets.only(bottom: bottom),
          itemCount: tracks.length,
          itemBuilder: (context, i) => TrackRow(track: tracks[i], showAlbum: true, onTap: () => PlaybackActions.playTracks(context, tracks, start: tracks[i])),
        ),
      );
    }
    return AmScaffold(
      title: title,
      body: LayoutBuilder(builder: (context, c) {
        final columns = (c.maxWidth / 190).floor().clamp(2, 6);
        final w = (c.maxWidth - AmTheme.gutter * 2 - AmTheme.gap * (columns - 1)) / columns;
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(AmTheme.gutter, 12, AmTheme.gutter, bottom),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: AmTheme.gap,
            mainAxisSpacing: 18,
            childAspectRatio: w / (w + 48),
          ),
          itemCount: items.length,
          itemBuilder: (context, i) => ResourceCard(resource: items[i], width: w),
        );
      }),
    );
  }
}
