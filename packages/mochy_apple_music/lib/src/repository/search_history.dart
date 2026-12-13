import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Recent Apple Music searches, kept on this device only.
class SearchHistory extends ChangeNotifier {
  SearchHistory._(this._prefs, this._items);

  static const _key = 'mochy.apple_music.recent_searches';
  static const maxItems = 20;

  final SharedPreferencesAsync _prefs;
  List<String> _items;

  static Future<SearchHistory> load({SharedPreferencesAsync? prefs}) async {
    final p = prefs ?? SharedPreferencesAsync();
    return SearchHistory._(p, await p.getStringList(_key) ?? []);
  }

  List<String> get items => List.unmodifiable(_items);

  Future<void> add(String term) async {
    final t = term.trim();
    if (t.isEmpty) return;
    _items = [t, ..._items.where((e) => e.toLowerCase() != t.toLowerCase())].take(maxItems).toList();
    notifyListeners();
    await _prefs.setStringList(_key, _items);
  }

  Future<void> remove(String term) async {
    _items = _items.where((e) => e != term).toList();
    notifyListeners();
    await _prefs.setStringList(_key, _items);
  }

  Future<void> clear() async {
    _items = [];
    notifyListeners();
    await _prefs.remove(_key);
  }
}
