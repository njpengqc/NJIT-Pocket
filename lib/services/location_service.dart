import 'package:flutter/services.dart';

class DeviceLocation {
  const DeviceLocation({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

/// 通过 Android 原生定位获取大致位置，避免引入额外插件。
class LocationService {
  const LocationService._();

  static const MethodChannel _channel = MethodChannel('njit_pocket/native');

  static Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestLocationPermission') ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<DeviceLocation?> current() async {
    try {
      final Map<dynamic, dynamic>? raw =
          await _channel.invokeMethod<Map<dynamic, dynamic>>('getLocation');
      if (raw == null) return null;
      final double? latitude = (raw['lat'] as num?)?.toDouble();
      final double? longitude = (raw['lon'] as num?)?.toDouble();
      if (latitude == null || longitude == null) return null;
      return DeviceLocation(latitude: latitude, longitude: longitude);
    } catch (_) {
      return null;
    }
  }
}
