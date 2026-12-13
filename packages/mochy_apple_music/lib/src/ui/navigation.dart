import 'package:flutter/material.dart';

import '../domain/models.dart';
import 'screens/album_screen.dart';
import 'screens/artist_screen.dart';
import 'screens/playlist_screen.dart';
import 'screens/resource_list_screen.dart';
import 'widgets/actions.dart';

/// In-module navigation. Pushes onto the current tab's navigator so each tab
/// keeps its own back stack.
class AmNavigation {
  const AmNavigation._();

  static Future<void> open(BuildContext context, AppleResource r) async {
    switch (r) {
      case AppleAlbum(:final id, :final isLibrary):
        await Navigator.of(context).push(AlbumScreen.route(id, library: isLibrary, preview: r));
      case AppleArtist(:final id, :final isLibrary, :final catalogId):
        if (isLibrary && catalogId == null) {
          await Navigator.of(context).push(LibraryArtistScreen.route(r));
        } else {
          await Navigator.of(context).push(ArtistScreen.route(isLibrary ? catalogId! : id, preview: r));
        }
      case ApplePlaylist(:final id, :final isLibrary):
        await Navigator.of(context).push(PlaylistScreen.route(id, library: isLibrary, preview: r));
      case AppleTrack():
        await PlaybackActions.playTracks(context, [r]);
      case AppleStation():
        await PlaybackActions.playStation(context, r);
    }
  }

  static Future<void> openAlbumId(BuildContext context, String id) => Navigator.of(context).push(AlbumScreen.route(id));

  static Future<void> openArtistId(BuildContext context, String id) => Navigator.of(context).push(ArtistScreen.route(id));

  static Future<void> openList(BuildContext context, String title, List<AppleResource> items) =>
      Navigator.of(context).push(ResourceListScreen.route(title, items));
}
