import 'dart:convert';
import 'dart:io';

class WeatherData {
  const WeatherData({
    required this.temperature,
    required this.feelsLike,
    required this.description,
    required this.city,
    required this.alerts,
    required this.updatedAt,
    required this.deviceLocation,
  });

  final double temperature;
  final double feelsLike;
  final String description;
  final String city;
  final List<String> alerts;
  final DateTime updatedAt;
  final bool deviceLocation;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'temp': temperature,
        'feels': feelsLike,
        'desc': description,
        'city': city,
        'alerts': alerts,
        'updated': updatedAt.toIso8601String(),
        'device': deviceLocation,
      };

  factory WeatherData.fromJson(Map<String, dynamic> json) {
    final dynamic alerts = json['alerts'];
    return WeatherData(
      temperature: (json['temp'] as num?)?.toDouble() ?? 0,
      feelsLike: (json['feels'] as num?)?.toDouble() ?? 0,
      description: (json['desc'] ?? '').toString(),
      city: (json['city'] ?? '').toString(),
      alerts: alerts is List
          ? alerts.map((dynamic item) => item.toString()).toList()
          : <String>[],
      updatedAt:
          DateTime.tryParse((json['updated'] ?? '').toString()) ?? DateTime.now(),
      deviceLocation: json['device'] == true,
    );
  }
}

/// 天气数据：wttr.in 实时天气 + 中国气象局预警（按南京/江宁/江苏过滤）。
class WeatherService {
  WeatherService._();

  static final WeatherService instance = WeatherService._();

  static const double defaultLatitude = 31.945;
  static const double defaultLongitude = 118.865;
  static const String defaultCity = '南京工程学院 · 江宁';

  static const String _ua =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';

  Future<String> _get(Uri uri) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final HttpClientRequest request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, _ua);
      final HttpClientResponse response =
          await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      return response.transform(utf8.decoder).join();
    } finally {
      client.close(force: true);
    }
  }

  Future<WeatherData> fetch({
    double? latitude,
    double? longitude,
    bool deviceLocation = false,
  }) async {
    final double lat = latitude ?? defaultLatitude;
    final double lon = longitude ?? defaultLongitude;

    final Uri uri = Uri.parse(
      'https://wttr.in/${lat.toStringAsFixed(3)},${lon.toStringAsFixed(3)}'
      '?format=j1&lang=zh',
    );
    final Map<String, dynamic> root;
    try {
      final dynamic decoded = jsonDecode(await _get(uri));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      root = decoded;
    } catch (_) {
      throw Exception('天气服务暂时不可用');
    }

    final List<dynamic> currents =
        (root['current_condition'] as List<dynamic>?) ?? <dynamic>[];
    if (currents.isEmpty) throw Exception('天气数据为空');
    final Map<String, dynamic> current = currents.first as Map<String, dynamic>;

    double parseDouble(dynamic value) =>
        double.tryParse(value?.toString() ?? '') ?? 0;

    String description = '';
    final dynamic langZh = current['lang_zh'];
    if (langZh is List && langZh.isNotEmpty && langZh.first is Map) {
      description = ((langZh.first as Map)['value'] ?? '').toString();
    }
    if (description.isEmpty) {
      final dynamic desc = current['weatherDesc'];
      if (desc is List && desc.isNotEmpty && desc.first is Map) {
        description = ((desc.first as Map)['value'] ?? '').toString();
      }
    }

    final List<String> alerts = await _fetchAlerts();

    return WeatherData(
      temperature: parseDouble(current['temp_C']),
      feelsLike: parseDouble(current['FeelsLikeC']),
      description: description.isEmpty ? '天气' : description,
      city: deviceLocation ? '当前位置' : defaultCity,
      alerts: alerts,
      updatedAt: DateTime.now(),
      deviceLocation: deviceLocation,
    );
  }

  Future<List<String>> _fetchAlerts() async {
    try {
      final String body = await _get(
        Uri.parse('https://www.nmc.cn/rest/findAlarm?pageNo=1&pageSize=100'),
      );
      final dynamic decoded = jsonDecode(body);
      if (decoded is! Map) return <String>[];
      final dynamic data = decoded['data'];
      final dynamic page = data is Map ? data['page'] : null;
      final dynamic list = page is Map ? page['list'] : null;
      if (list is! List) return <String>[];
      final List<String> result = <String>[];
      for (final dynamic item in list) {
        if (item is! Map) continue;
        final String title = (item['title'] ?? '').toString();
        if (title.contains('南京') ||
            title.contains('江宁') ||
            title.contains('江苏')) {
          if (!result.contains(title)) result.add(title);
        }
      }
      return result.take(3).toList();
    } catch (_) {
      return <String>[];
    }
  }
}
