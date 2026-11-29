import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/weather_service.dart';

class WeatherController extends ChangeNotifier {
  static const String _cacheKey = 'weather_cache_v1';
  static const Duration cacheTtl = Duration(minutes: 20);

  WeatherData? _data;
  bool _loading = false;
  String? _error;
  bool _disposed = false;

  WeatherData? get data => _data;

  bool get loading => _loading;

  String? get error => _error;

  bool get hasAlerts => _data?.alerts.isNotEmpty == true;

  Future<void> load({bool force = false}) async {
    if (_loading) return;

    await _loadCache();
    if (!force &&
        _data != null &&
        DateTime.now().difference(_data!.updatedAt) < cacheTtl) {
      _notify();
      return;
    }

    _loading = true;
    _error = null;
    _notify();

    try {
      final Position? position = await _currentPosition();
      final WeatherData data = await WeatherService.instance.fetch(
        latitude: position?.latitude,
        longitude: position?.longitude,
        deviceLocation: position != null,
      );
      _data = data;
      await _saveCache(data);
    } catch (error) {
      _error = '天气加载失败，点击重试';
      if (_data == null) await _loadCache();
    } finally {
      _loading = false;
      _notify();
    }
  }

  Future<void> requestLocationPermission() async {
    try {
      final LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
    } catch (_) {
      // 权限不可用时使用默认位置。
    }
  }

  Future<void> clearCache() async {
    _data = null;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheKey);
    } catch (_) {
      // ignore
    }
    _notify();
  }

  Future<Position?> _currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadCache() async {
    if (_data != null) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return;
      final dynamic decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _data = WeatherData.fromJson(decoded);
      }
    } catch (_) {
      // ignore
    }
  }

  Future<void> _saveCache(WeatherData data) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(data.toJson()));
    } catch (_) {
      // ignore
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
