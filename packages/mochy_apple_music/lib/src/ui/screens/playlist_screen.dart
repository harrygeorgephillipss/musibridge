import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../domain/models.dart';
import '../theme/am_theme.dart';
import '../widgets/actions.dart';
import '../widgets/detail_header.dart';
import '../widgets/menus.dart';
import '../widgets/page.dart';
import '../widgets/rows.dart';
import '../widgets/states.dart';

/// Editorial, catalogue or library playlist. Tracks page in as you scroll.
class PlaylistScreen extends StatefulWidget {
  const PlaylistScreen({super.key, required this.id, this.library = false, this.preview});

  final String id;
  final bool library;
  final AppleResource? preview;

  static Route<void> route(String id, {bool library = false, AppleResource? preview}) =>
      MaterialPageRoute(builder: (_) => PlaylistScreen(id: id, library: library, preview: preview));

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen> {
  ApplePlaylist? _playlist;
  List<AppleTrack> _tracks = [];
  int? _next;
  Object? _error;
  bool _loadingMore = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_playlist == null && _error == null) _load();
  }

  Future<void> _load({bool refresh = false}) async {
    setState(() => _error = null);
    try {
      final p = await AppleMusicScope.of(context).repository.playlist(widget.id, library: widget.library);
      if (!mounted) return;
      setState(() {
        _playlist = p;
        _tracks = [...p.tracks];
        _next = p.tracksNextOffset;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Loads the next page; returns false if nothing was loaded.
  Future<bool> _more() async {
    if (_loadingMore || _next == null) return false;
    setState(() => _loadingMore = true);
    try {
      final page = await AppleMusicScope.of(context).repository.playlistMore(widget.id, _next!, library: widget.library);
      if (!mounted) return false;
      setState(() {
        _tracks.addAll(page.items);
        _next = page.nextOffset;
      });
      return true;
    } catch (_) {
      if (mounted) showAmSnack(context, 'Couldn’t load more songs.');
      return false;
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  /// Loads every page (up to Apple's practical limit) before shuffling the whole playlist.
  Future<List<AppleTrack>> _allTracks() async {
    while (_next != null && _tracks.length < 5000) {
      if (!await _more()) break;
    }
    return _tracks;
  }

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final p = _playlist;
    return AmScaffold(
      actions: [
        if (p != null) IconButton(tooltip: 'More', icon: const Icon(Icons.more_horiz_rounded), onPressed: () => showResourceMenu(context, p)),
      ],
      body: _error != null
          ? ErrorView(error: _error!, onRetry: _load)
          : p == null
              ? const TrackListSkeleton()
              : NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.extentAfter < 800) _more();
                    return false;
                  },
                  child: ListView.builder(
                    padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 150),
                    itemCount: _tracks.length + 2,
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        final updated = p.lastModified == null ? null : 'Updated ${MaterialLocalizations.of(context).formatMediumDate(p.lastModified!)}';
                        return DetailHeader(
                          artwork: p.artwork,
                          title: p.name,
                          subtitle: p.curatorName ?? (p.isLibrary ? 'Your playlist' : null),
                          meta: updated,
                          description: p.description,
                          onPlay: _tracks.isEmpty ? null : () => PlaybackActions.playTracks(context, _tracks),
                          onShuffle: _tracks.isEmpty
                              ? null
                              : () async {
                                  final all = await _allTracks();
                                  if (context.mounted) await PlaybackActions.playTracks(context, all, shuffle: true);
                                },
                        );
                      }
                      if (i == _tracks.length + 1) {
                        if (_next != null) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
                        if (_tracks.isEmpty) {
                          return MessageView(
                            compact: true,
                            icon: Icons.queue_music_rounded,
                            title: 'No songs yet',
                            message: p.canEdit ? 'Add songs from any song’s menu with “Add to a Playlist”.' : null,
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 16, AmTheme.gutter, 0),
                          child: Text(
                            '${_tracks.length} song${_tracks.length == 1 ? '' : 's'}, ${formatLongDuration(_tracks.fold(Duration.zero, (s, x) => s + (x.duration ?? Duration.zero)))}',
                            style: t.footnote,
                          ),
                        );
                      }
                      final tr = _tracks[i - 1];
                      return TrackRow(track: tr, showAlbum: true, onTap: () => PlaybackActions.playTracks(context, _tracks, start: tr));
                    },
                  ),
                ),
    );
  }
}
