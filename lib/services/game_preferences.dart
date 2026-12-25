import 'package:shared_preferences/shared_preferences.dart';

/// The same key/value interface for persisted progress and a playtest session.
class GamePreferences {
  GamePreferences.memory() : _persistent = null;
  GamePreferences._(this._persistent);

  final SharedPreferences? _persistent;
  final _values = <String, Object>{};

  static Future<GamePreferences> open() async =>
      GamePreferences._(await SharedPreferences.getInstance());

  Object? get(String key) => _persistent?.get(key) ?? _values[key];
  String? getString(String key) => get(key) as String?;
  int? getInt(String key) => get(key) as int?;
  bool? getBool(String key) => get(key) as bool?;
  List<String>? getStringList(String key) =>
      (get(key) as List<String>?)?.toList();
  Set<String> getKeys() => _persistent?.getKeys() ?? _values.keys.toSet();
  bool containsKey(String key) => get(key) != null;

  Future<void> setString(String key, String value) async {
    if (_persistent case final prefs?) {
      await prefs.setString(key, value);
    } else {
      _values[key] = value;
    }
  }

  Future<void> setBool(String key, bool value) async {
    if (_persistent case final prefs?) {
      await prefs.setBool(key, value);
    } else {
      _values[key] = value;
    }
  }

  Future<void> setInt(String key, int value) async {
    if (_persistent case final prefs?) {
      await prefs.setInt(key, value);
    } else {
      _values[key] = value;
    }
  }

  Future<void> setStringList(String key, List<String> value) async {
    if (_persistent case final prefs?) {
      await prefs.setStringList(key, value);
    } else {
      _values[key] = value.toList();
    }
  }

  Future<void> remove(String key) async {
    if (_persistent case final prefs?) {
      await prefs.remove(key);
    } else {
      _values.remove(key);
    }
  }

  Future<void> clear() async {
    if (_persistent case final prefs?) {
      await prefs.clear();
    } else {
      _values.clear();
    }
  }
}
