/// Defensive readers for Apple Music API JSON (`Map<String, dynamic>` from the
/// callable proxy). Apple omits attributes freely, so every reader tolerates
/// absence and wrong types instead of throwing.
library;

typedef Json = Map<String, dynamic>;

Json asJson(Object? v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.map((k, value) => MapEntry(k.toString(), value));
  return const {};
}

List<Json> asJsonList(Object? v) {
  if (v is! List) return const [];
  return [for (final e in v) if (e is Map) asJson(e)];
}

String? readString(Json m, String key) {
  final v = m[key];
  if (v is String && v.isNotEmpty) return v;
  return null;
}

int? readInt(Json m, String key) {
  final v = m[key];
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

bool readBool(Json m, String key) => m[key] == true;

List<String> readStrings(Json m, String key) {
  final v = m[key];
  if (v is! List) return const [];
  return [for (final e in v) if (e is String) e];
}

/// Parses Apple dates: "2024-03-01", "2024", or full ISO-8601 timestamps.
DateTime? readDate(Json m, String key) {
  final s = readString(m, key);
  if (s == null) return null;
  if (RegExp(r'^\d{4}$').hasMatch(s)) return DateTime(int.parse(s));
  return DateTime.tryParse(s);
}

/// `attributes.playParams` tells us whether an item can be played and its catalogue id.
class PlayParams {
  const PlayParams({required this.id, required this.kind, this.catalogId, this.isLibrary = false});

  final String id;
  final String kind;
  final String? catalogId;
  final bool isLibrary;

  static PlayParams? from(Json attributes) {
    final p = asJson(attributes['playParams']);
    final id = readString(p, 'id');
    final kind = readString(p, 'kind');
    if (id == null || kind == null) return null;
    return PlayParams(id: id, kind: kind, catalogId: readString(p, 'catalogId'), isLibrary: readBool(p, 'isLibrary'));
  }
}

/// Editorial copy (`editorialNotes.short`/`standard`) can contain simple HTML.
String? stripHtml(String? s) {
  if (s == null) return null;
  final text = s
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p>\s*<p>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .trim();
  return text.isEmpty ? null : text;
}

String? editorialNotes(Json attributes, {bool preferShort = false}) {
  final n = asJson(attributes['editorialNotes']);
  final a = stripHtml(readString(n, preferShort ? 'short' : 'standard'));
  final b = stripHtml(readString(n, preferShort ? 'standard' : 'short'));
  return a ?? b;
}
