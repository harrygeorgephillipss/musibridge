import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../data/errors.dart';
import '../../domain/models.dart';
import '../navigation.dart';
import '../theme/am_theme.dart';
import 'actions.dart';
import 'artwork.dart';
import 'states.dart';

/// Context menu for any resource. Every entry performs a real operation;
/// entries that cannot apply (e.g. "Add to Library" when not connected) are omitted.
Future<void> showResourceMenu(BuildContext context, AppleResource resource) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    backgroundColor: AmTheme.of(context).elevated,
    builder: (_) => _ResourceMenu(resource: resource, hostContext: context),
  );
}

class _ResourceMenu extends StatefulWidget {
  const _ResourceMenu({required this.resource, required this.hostContext});

  final AppleResource resource;
  final BuildContext hostContext;

  @override
  State<_ResourceMenu> createState() => _ResourceMenuState();
}

class _ResourceMenuState extends State<_ResourceMenu> {
  bool? _favourite;

  AppleResource get r => widget.resource;

  @override
  void initState() {
    super.initState();
    final module = AppleMusicScope.of(widget.hostContext);
    if (module.auth.isConnected && AppleMusicRepositoryFavourites.supports(r)) {
      module.repository.isFavourite(r).then((v) {
        if (mounted) setState(() => _favourite = v);
      }).catchError((Object _) {});
    }
  }

  /// Resolves the songs an album/playlist/track stands for.
  Future<List<AppleTrack>> _tracks() async {
    final repo = AppleMusicScope.of(widget.hostContext).repository;
    return switch (r) {
      final AppleTrack t => [t],
      final AppleAlbum a => (await repo.album(a.id, library: a.isLibrary)).tracks,
      final ApplePlaylist p => (await repo.playlist(p.id, library: p.isLibrary)).tracks,
      _ => const <AppleTrack>[],
    };
  }

  /// Resolves the resource's tracks, then acts only if the host is still mounted.
  void _runTracks(Future<void> Function(BuildContext host, List<AppleTrack> tracks) action) => _run((h) async {
        final tracks = await _tracks();
        if (h.mounted) await action(h, tracks);
      });

  void _run(Future<void> Function(BuildContext host) action) {
    final host = widget.hostContext;
    Navigator.of(context).pop();
    PlaybackActions.guard(host, () => action(host));
  }

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final module = AppleMusicScope.of(widget.hostContext);
    final connected = module.auth.isConnected;
    final hasTracks = r is AppleTrack || r is AppleAlbum || r is ApplePlaylist;
    final track = r is AppleTrack ? r as AppleTrack : null;
    final canAddToLibrary = connected &&
        !r.isLibrary &&
        (r is AppleTrack || r is AppleAlbum || (r is ApplePlaylist && (r as ApplePlaylist).catalogId != null));

    Widget item(IconData icon, String label, VoidCallback onTap) => ListTile(
          leading: Icon(icon, color: t.textPrimary),
          title: Text(label, style: t.callout),
          onTap: onTap,
        );

    return SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 0, AmTheme.gutter, 12),
            child: Row(children: [
              ArtworkImage(artwork: r.artwork, size: 56, radius: AmTheme.radiusSmall, circle: r is AppleArtist),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.title, style: t.headline, maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (r.subtitle != null) Text(r.subtitle!, style: t.footnote, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ]),
          ),
          Divider(height: 1, color: t.separator),
          if (r is AppleStation)
            item(Icons.radio_rounded, 'Play Station', () => _run((h) => PlaybackActions.playStation(h, r as AppleStation))),
          if (hasTracks && r is! AppleTrack) ...[
            item(Icons.play_arrow_rounded, 'Play', () => _runTracks((h, ts) => PlaybackActions.playTracks(h, ts))),
            item(Icons.shuffle_rounded, 'Shuffle', () => _runTracks((h, ts) => PlaybackActions.playTracks(h, ts, shuffle: true))),
          ],
          if (hasTracks) ...[
            item(Icons.playlist_play_rounded, 'Play Next', () => _runTracks((h, ts) => PlaybackActions.playNext(h, ts))),
            item(Icons.queue_music_rounded, 'Add to Queue', () => _runTracks((h, ts) => PlaybackActions.addToQueue(h, ts))),
          ],
          if (canAddToLibrary)
            item(Icons.add_rounded, 'Add to Library', () => _run((h) async {
                  await module.repository.addToLibrary(r);
                  if (h.mounted) showAmSnack(h, 'Added to your library');
                })),
          if (connected && hasTracks)
            item(Icons.playlist_add_rounded, 'Add to a Playlist…', () {
              final host = widget.hostContext;
              Navigator.of(context).pop();
              _tracks().then((tracks) {
                if (host.mounted) showAddToPlaylistSheet(host, tracks);
              }).catchError((Object e) {
                if (host.mounted) showAmSnack(host, e is AppleMusicException ? e.message : 'Couldn’t load songs.');
              });
            }),
          if (_favourite != null)
            item(_favourite! ? Icons.star_rounded : Icons.star_outline_rounded, _favourite! ? 'Remove from Favourites' : 'Favourite',
                () => _run((h) async {
                      await module.repository.setFavourite(r, !_favourite!);
                      if (h.mounted) showAmSnack(h, _favourite! ? 'Removed from Favourites' : 'Added to Favourites');
                    })),
          if (track?.albumId != null && !track!.isLibrary)
            item(Icons.album_outlined, 'Go to Album', () {
              Navigator.of(context).pop();
              AmNavigation.openAlbumId(widget.hostContext, track.albumId!);
            }),
          if (track != null && track.artistIds.isNotEmpty && !track.isLibrary)
            item(Icons.person_outline_rounded, 'Go to Artist', () {
              Navigator.of(context).pop();
              AmNavigation.openArtistId(widget.hostContext, track.artistIds.first);
            }),
          if (r is AppleArtist)
            item(Icons.person_outline_rounded, 'Go to Artist', () {
              Navigator.of(context).pop();
              AmNavigation.open(widget.hostContext, r);
            }),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
}

/// Which resources can carry an Apple "love" rating.
class AppleMusicRepositoryFavourites {
  static bool supports(AppleResource r) => r is AppleTrack || r is AppleAlbum || r is ApplePlaylist;
}

/// Lists the user's editable library playlists, plus "New Playlist".
Future<void> showAddToPlaylistSheet(BuildContext context, List<AppleTrack> tracks) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AmTheme.of(context).elevated,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      builder: (_, controller) => _AddToPlaylist(tracks: tracks, controller: controller, hostContext: context),
    ),
  );
}

class _AddToPlaylist extends StatelessWidget {
  const _AddToPlaylist({required this.tracks, required this.controller, required this.hostContext});

  final List<AppleTrack> tracks;
  final ScrollController controller;
  final BuildContext hostContext;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final repo = AppleMusicScope.of(hostContext).repository;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 0, AmTheme.gutter, 8),
        child: Align(alignment: Alignment.centerLeft, child: Text('Add to Playlist', style: t.title3)),
      ),
      ListTile(
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(AmTheme.radiusSmall)),
          child: Icon(Icons.add_rounded, color: t.accent),
        ),
        title: Text('New Playlist…', style: t.callout.copyWith(color: t.accent)),
        onTap: () {
          Navigator.of(context).pop();
          showCreatePlaylistSheet(hostContext, tracks: tracks);
        },
      ),
      Expanded(
        child: AsyncView<List<ApplePlaylist>>(
          load: (_) => repo.editablePlaylists(),
          loading: const TrackListSkeleton(rows: 5),
          isEmpty: (p) => p.isEmpty,
          empty: const MessageView(compact: true, icon: Icons.queue_music_rounded, title: 'No playlists yet', message: 'Create one to start collecting songs.'),
          builder: (context, playlists, _) => ListView.builder(
            controller: controller,
            itemCount: playlists.length,
            itemBuilder: (context, i) {
              final p = playlists[i];
              return ListTile(
                leading: ArtworkImage(artwork: p.artwork, size: 48, radius: AmTheme.radiusSmall, fallbackIcon: Icons.queue_music_rounded),
                title: Text(p.name, style: t.callout),
                onTap: () async {
                  Navigator.of(context).pop();
                  final ok = await PlaybackActions.guard(hostContext, () => repo.addToPlaylist(p, tracks));
                  if (ok && hostContext.mounted) showAmSnack(hostContext, 'Added to “${p.name}”');
                },
              );
            },
          ),
        ),
      ),
    ]);
  }
}

/// Creates a library playlist. Reports success only after Apple confirms.
Future<ApplePlaylist?> showCreatePlaylistSheet(BuildContext context, {List<AppleTrack> tracks = const []}) {
  return showModalBottomSheet<ApplePlaylist>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AmTheme.of(context).elevated,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _CreatePlaylist(tracks: tracks, hostContext: context),
    ),
  );
}

class _CreatePlaylist extends StatefulWidget {
  const _CreatePlaylist({required this.tracks, required this.hostContext});

  final List<AppleTrack> tracks;
  final BuildContext hostContext;

  @override
  State<_CreatePlaylist> createState() => _CreatePlaylistState();
}

class _CreatePlaylistState extends State<_CreatePlaylist> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = AppleMusicScope.of(widget.hostContext).repository;
      final p = await repo.createPlaylist(_name.text.trim(), description: _description.text, tracks: widget.tracks);
      if (!mounted) return;
      Navigator.of(context).pop(p);
      if (widget.hostContext.mounted) showAmSnack(widget.hostContext, 'Created “${p.name}”');
    } on AppleMusicException catch (e) {
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    InputDecoration deco(String label) => InputDecoration(
          labelText: label,
          filled: true,
          fillColor: t.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 0, AmTheme.gutter, AmTheme.gutter),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('New Playlist', style: t.title3),
          if (widget.tracks.isNotEmpty) Text('${widget.tracks.length} song${widget.tracks.length == 1 ? '' : 's'}', style: t.footnote),
          const SizedBox(height: 16),
          TextField(controller: _name, autofocus: true, maxLength: 100, textCapitalization: TextCapitalization.sentences, decoration: deco('Name'), onChanged: (_) => setState(() {})),
          const SizedBox(height: 8),
          TextField(controller: _description, maxLength: 300, maxLines: 3, minLines: 1, decoration: deco('Description (optional)')),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: t.footnote.copyWith(color: Theme.of(context).colorScheme.error))),
          const SizedBox(height: 12),
          _busy
              ? const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
              : PillButton(label: 'Create', expand: true, onPressed: _name.text.trim().isEmpty ? null : _create),
        ]),
      ),
    );
  }
}
