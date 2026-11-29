import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 本地偏好：主题、置顶入口、上次访问。
class SettingsController extends ChangeNotifier {
  static const String _kThemeMode = 'theme_mode';
  static const String _kFavorites = 'favorites';
  static const String _kLastSite = 'last_site_id';
  static const String _kPreviewUpdates = 'preview_updates';

  SharedPreferences? _prefs;

  ThemeMode _themeMode = ThemeMode.system;
  Set<String> _favorites = <String>{};
  String? _lastSiteId;
  bool _previewUpdates = false;
  bool _loaded = false;

  ThemeMode get themeMode => _themeMode;

  Set<String> get favorites => Set<String>.unmodifiable(_favorites);

  String? get lastSiteId => _lastSiteId;

  bool get previewUpdates => _previewUpdates;

  bool get loaded => _loaded;

  bool isFavorite(String siteId) => _favorites.contains(siteId);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _prefs = prefs;
      _themeMode = _decodeThemeMode(prefs.getString(_kThemeMode));
      _favorites = (prefs.getStringList(_kFavorites) ?? <String>[]).toSet();
      _lastSiteId = prefs.getString(_kLastSite);
      _previewUpdates = prefs.getBool(_kPreviewUpdates) ?? false;
    } catch (_) {
      // 读取失败时退回默认配置，不阻塞启动。
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    await _prefs?.setString(_kThemeMode, mode.name);
  }

  Future<void> toggleFavorite(String siteId) async {
    if (_favorites.contains(siteId)) {
      _favorites = <String>{..._favorites}..remove(siteId);
    } else {
      _favorites = <String>{..._favorites, siteId};
    }
    notifyListeners();
    await _prefs?.setStringList(_kFavorites, _favorites.toList());
  }

  Future<void> setLastSite(String? siteId) async {    _lastSiteId = siteId;
    notifyListeners();
    if (siteId == null) {
      await _prefs?.remove(_kLastSite);
    } else {
      await _prefs?.setString(_kLastSite, siteId);
    }
  }

  Future<void> setPreviewUpdates(bool value) async {
    if (_previewUpdates == value) return;
    _previewUpdates = value;
    notifyListeners();
    await _prefs?.setBool(_kPreviewUpdates, value);
  }

  static ThemeMode _decodeThemeMode(String? value) {
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }
}
