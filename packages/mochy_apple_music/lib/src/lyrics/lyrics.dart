import 'package:flutter/foundation.dart';
import 'package:xml/xml.dart';

import '../domain/models.dart';

@immutable
class LyricsLine {
  const LyricsLine({required this.text, this.start, this.end});

  final String text;

  /// Null for unsynchronised lyrics.
  final Duration? start;
  final Duration? end;
}

@immutable
class Lyrics {
  const Lyrics({required this.lines, required this.synced, this.attribution});

  final List<LyricsLine> lines;

  /// True only when the source supplied real timing for every line.
  final bool synced;

  /// Credit text the source requires (songwriters, provider).
  final String? attribution;

  /// Index of the line being sung at [position], or -1 before the first line.
  int lineAt(Duration position) {
    if (!synced) return -1;
    var lo = 0, hi = lines.length - 1, found = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (lines[mid].start! <= position) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return found;
  }
}

/// Supplies lyrics from a source Mochy is licensed to use.
///
/// Apple's public Apple Music API does not offer lyrics to third-party apps,
/// so the module ships with [NoLyricsSource]. If Mochy licenses lyrics (e.g.
/// from a lyrics provider), implement this interface and pass it to
/// `AppleMusicModule`. Never synthesise timing: return `synced: false` when
/// the source has no timestamps.
abstract interface class LyricsSource {
  /// Returns lyrics, or null if the source has none for [track].
  Future<Lyrics?> lyricsFor(AppleTrack track);
}

class NoLyricsSource implements LyricsSource {
  const NoLyricsSource();

  @override
  Future<Lyrics?> lyricsFor(AppleTrack track) async => null;
}

/// Parses TTML (the timed-text format used by licensed lyrics feeds).
/// Lines without `begin` make the whole document unsynchronised.
Lyrics? parseTtmlLyrics(String ttml) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(ttml);
  } on XmlException {
    return null;
  }
  final lines = <LyricsLine>[];
  var synced = true;
  for (final p in doc.findAllElements('p')) {
    final text = p.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) continue;
    final begin = parseTtmlTime(p.getAttribute('begin'));
    final end = parseTtmlTime(p.getAttribute('end'));
    if (begin == null) synced = false;
    lines.add(LyricsLine(text: text, start: begin, end: end));
  }
  if (lines.isEmpty) return null;
  if (!synced) return Lyrics(lines: [for (final l in lines) LyricsLine(text: l.text)], synced: false);
  lines.sort((a, b) => a.start!.compareTo(b.start!));
  return Lyrics(lines: lines, synced: true);
}

/// TTML clock values: "12.5s", "750ms", "1:02.345", "00:01:02.345", "62.3".
Duration? parseTtmlTime(String? v) {
  if (v == null) return null;
  final s = v.trim();
  final unit = RegExp(r'^([0-9]+(?:\.[0-9]+)?)(h|m|s|ms)$').firstMatch(s);
  if (unit != null) {
    final n = double.parse(unit.group(1)!);
    final ms = switch (unit.group(2)) {
      'h' => n * 3600000,
      'm' => n * 60000,
      's' => n * 1000,
      _ => n,
    };
    return Duration(microseconds: (ms * 1000).round());
  }
  final parts = s.split(':');
  if (parts.isEmpty || parts.length > 3) return null;
  var seconds = 0.0;
  for (final part in parts) {
    final n = double.tryParse(part);
    if (n == null) return null;
    seconds = seconds * 60 + n;
  }
  return Duration(microseconds: (seconds * 1e6).round());
}
