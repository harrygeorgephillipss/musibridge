import 'dart:async';

import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../data/errors.dart';
import '../../domain/models.dart';
import '../../repository/apple_music_repository.dart';
import '../apple_music_home.dart';
import '../navigation.dart';
import '../theme/am_theme.dart';
import '../widgets/actions.dart';
import '../widgets/rows.dart';
import '../widgets/states.dart';
import 'browse_screen.dart';

enum _Scope { catalog, library }

enum _Filter {
  top('Top Results', null),
  songs('Songs', 'songs'),
  albums('Albums', 'albums'),
  artists('Artists', 'artists'),
  playlists('Playlists', 'playlists');

  const _Filter(this.label, this.apiType);
  final String label;
  final String? apiType;
}

/// Apple Music search: suggestions while typing (debounced), recent searches,
/// result filters with pagination, and search within the user's library.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  _Scope _scope = _Scope.catalog;
  _Filter _filter = _Filter.top;

  String _typed = '';
  String? _submitted;
  Future<AppleSearchSuggestions>? _suggestions;

  // Results state.
  AppleSearchResult? _result;
  Object? _error;
  bool _loading = false;
  final Map<_Filter, List<AppleResource>> _paged = {};
  final Map<_Filter, int?> _nextOffset = {};
  bool _pageLoading = false;
  int _requestId = 0;

  AppleMusicModule get _module => AppleMusicScope.of(context);

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    setState(() {
      _typed = v;
      _submitted = null;
    });
    _debounce?.cancel();
    if (v.trim().length < 2 || _scope == _Scope.library) {
      setState(() => _suggestions = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _suggestions = _module.api.searchSuggestions(v.trim()));
    });
  }

  Future<void> _submit(String term) async {
    final q = term.trim();
    if (q.isEmpty) return;
    _debounce?.cancel();
    _focus.unfocus();
    _controller.value = TextEditingValue(text: q, selection: TextSelection.collapsed(offset: q.length));
    final id = ++_requestId;
    setState(() {
      _typed = q;
      _submitted = q;
      _loading = true;
      _error = null;
      _result = null;
      _paged.clear();
      _nextOffset.clear();
      _filter = _Filter.top;
    });
    unawaited(_module.searchHistory.add(q));
    try {
      final r = _scope == _Scope.library ? await _module.api.searchLibrary(q) : await _module.api.search(q);
      if (id != _requestId || !mounted) return;
      setState(() {
        _result = r;
        _paged[_Filter.songs] = r.songs.items;
        _paged[_Filter.albums] = r.albums.items;
        _paged[_Filter.artists] = r.artists.items;
        _paged[_Filter.playlists] = r.playlists.items;
        _nextOffset[_Filter.songs] = r.songs.nextOffset;
        _nextOffset[_Filter.albums] = r.albums.nextOffset;
        _nextOffset[_Filter.artists] = r.artists.nextOffset;
        _nextOffset[_Filter.playlists] = r.playlists.nextOffset;
      });
    } catch (e) {
      if (id == _requestId && mounted) setState(() => _error = e);
    } finally {
      if (id == _requestId && mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    final f = _filter;
    final offset = _nextOffset[f];
    if (_pageLoading || offset == null || f.apiType == null || _submitted == null || _scope == _Scope.library) return;
    setState(() => _pageLoading = true);
    try {
      final r = await _module.api.search(_submitted!, types: [f.apiType!], offset: offset, topResults: false);
      final page = switch (f) {
        _Filter.songs => r.songs,
        _Filter.albums => r.albums,
        _Filter.artists => r.artists,
        _ => r.playlists,
      };
      if (!mounted) return;
      setState(() {
        _paged[f] = [...?_paged[f], ...page.items];
        _nextOffset[f] = page.nextOffset;
      });
    } catch (e) {
      if (mounted) showAmSnack(context, e is AppleMusicException ? e.message : 'Couldn’t load more results.');
    } finally {
      if (mounted) setState(() => _pageLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    return ColoredBox(
      color: t.background,
      child: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 12, AmTheme.gutter, 10),
            child: Text('Search', style: t.largeTitle),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              onChanged: _onChanged,
              onSubmitted: _submit,
              textInputAction: TextInputAction.search,
              style: t.body,
              decoration: InputDecoration(
                hintText: _scope == _Scope.library ? 'Your Library' : 'Artists, Songs, Albums and More',
                hintStyle: t.body.copyWith(color: t.textTertiary),
                prefixIcon: Icon(Icons.search_rounded, color: t.textTertiary),
                suffixIcon: _typed.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: Icon(Icons.cancel_rounded, color: t.textTertiary, size: 20),
                        onPressed: () {
                          _controller.clear();
                          _onChanged('');
                        },
                      ),
                filled: true,
                fillColor: t.surface,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ),
          if (_module.auth.isConnected)
            Padding(
              padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 10, AmTheme.gutter, 0),
              child: SegmentedButton<_Scope>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: _Scope.catalog, label: Text('Apple Music')),
                  ButtonSegment(value: _Scope.library, label: Text('Your Library')),
                ],
                selected: {_scope},
                onSelectionChanged: (s) {
                  setState(() => _scope = s.first);
                  if (_submitted != null) _submit(_submitted!);
                },
              ),
            ),
          const SizedBox(height: 8),
          Expanded(child: _body(t)),
        ]),
      ),
    );
  }

  Widget _body(AmTheme t) {
    if (_submitted != null) return _results(t);
    if (_typed.trim().length >= 2 && _suggestions != null) return _suggestionsView(t);
    return _idle(t);
  }

  Widget _idle(AmTheme t) {
    final history = _module.searchHistory;
    return ListenableBuilder(
      listenable: history,
      builder: (context, _) => ListView(padding: EdgeInsets.only(bottom: amBottomPadding(context)), children: [
        if (history.items.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 12, 8, 4),
            child: Row(children: [
              Expanded(child: Text('Recently Searched', style: t.title3)),
              TextButton(onPressed: history.clear, child: const Text('Clear')),
            ]),
          ),
          for (final h in history.items.take(8))
            ListTile(
              contentPadding: const EdgeInsets.only(left: AmTheme.gutter, right: 4),
              leading: Icon(Icons.history_rounded, color: t.textTertiary),
              title: Text(h, style: t.body),
              trailing: IconButton(tooltip: 'Remove', icon: Icon(Icons.close_rounded, color: t.textTertiary, size: 18), onPressed: () => history.remove(h)),
              onTap: () => _submit(h),
            ),
          const SizedBox(height: 16),
        ],
        AsyncView<BrowseData>(
          load: (_) => _module.repository.browse(),
          loading: const SizedBox(height: 200),
          builder: (context, data, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 8, AmTheme.gutter, 12), child: Text('Browse Categories', style: t.title3)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final g in (data.featuredGenres.isEmpty ? data.genres.take(16) : data.featuredGenres))
                  ActionChip(label: Text(g.name), onPressed: () => Navigator.of(context).push(GenreScreen.route(g))),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _suggestionsView(AmTheme t) {
    return FutureBuilder<AppleSearchSuggestions>(
      future: _suggestions,
      builder: (context, snap) {
        final s = snap.data;
        if (s == null) {
          return snap.hasError ? ErrorView(error: snap.error!, compact: true) : const LinearProgressIndicator(minHeight: 2);
        }
        return ListView(padding: EdgeInsets.only(bottom: amBottomPadding(context)), children: [
          for (final term in s.terms)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter),
              leading: Icon(Icons.search_rounded, color: t.textTertiary),
              title: Text(term, style: t.body),
              onTap: () => _submit(term),
            ),
          if (s.topResults.isNotEmpty) Divider(color: t.separator, indent: AmTheme.gutter),
          for (final r in s.topResults) _resultRow(r, s.topResults.whereType<AppleTrack>().toList()),
        ]);
      },
    );
  }

  Widget _results(AmTheme t) {
    if (_loading) return const TrackListSkeleton();
    if (_error != null) return ErrorView(error: _error!, onRetry: () => _submit(_submitted!));
    final r = _result;
    if (r == null || r.isEmpty) {
      return MessageView(icon: Icons.search_off_rounded, title: 'No Results', message: 'Try a new search for “$_submitted”.');
    }
    final filters = [
      if (_scope == _Scope.catalog && r.topResults.isNotEmpty) _Filter.top,
      for (final f in _Filter.values.skip(1))
        if ((_paged[f] ?? const []).isNotEmpty) f,
    ];
    final active = filters.contains(_filter) ? _filter : filters.first;
    return Column(children: [
      SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AmTheme.gutter - 4),
          children: [
            for (final f in filters)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(label: Text(f.label), selected: f == active, onSelected: (_) => setState(() => _filter = f)),
              ),
          ],
        ),
      ),
      Expanded(
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 500) _loadMore();
            return false;
          },
          child: _list(active, r),
        ),
      ),
    ]);
  }

  Widget _list(_Filter f, AppleSearchResult r) {
    final items = f == _Filter.top ? r.topResults : (_paged[f] ?? const <AppleResource>[]);
    final tracks = items.whereType<AppleTrack>().toList();
    final more = f != _Filter.top && _nextOffset[f] != null && _scope == _Scope.catalog;
    return ListView.builder(
      key: PageStorageKey('search-$f'),
      padding: EdgeInsets.only(bottom: amBottomPadding(context)),
      itemCount: items.length + (more ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == items.length) {
          return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
        }
        return _resultRow(items[i], tracks);
      },
    );
  }

  Widget _resultRow(AppleResource r, List<AppleTrack> queue) {
    if (r is AppleTrack) {
      return TrackRow(track: r, showAlbum: true, onTap: () => PlaybackActions.playTracks(context, queue.isEmpty ? [r] : queue, start: r));
    }
    return ResourceRow(resource: r, onTap: () => AmNavigation.open(context, r));
  }
}
