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
      updatedAt: DateTime.tryParse((json['updated'] ?? '').toString()) ??
          DateTime.now(),
      deviceLocation: json['device'] == true,
    );
  }
}

/// 天气数据：Open-Meteo 为主、wttr.in 兜底，预警来自中国气象局。
class WeatherService {
  WeatherService._();

  static final WeatherService instance = WeatherService._();

  static const double defaultLatitude = 31.945;
  static const double defaultLongitude = 118.865;
  static const String defaultCity = '南京工程学院 · 江宁';

  static const Map<int, String> _weatherCodes = <int, String>{
    0: '晴',
    1: '大部晴朗',
    2: '多云',
    3: '阴',
    45: '有雾',
    48: '雾凇',
    51: '毛毛雨',
    53: '小雨',
    55: '中雨',
    56: '冻毛毛雨',
    57: '冻雨',
    61: '小雨',
    63: '中雨',
    65: '大雨',
    66: '冻雨',
    67: '强冻雨',
    71: '小雪',
    73: '中雪',
    75: '大雪',
    77: '米雪',
    80: '阵雨',
    81: '强阵雨',
    82: '暴雨',
    85: '阵雪',
    86: '强阵雪',
    95: '雷阵雨',
    96: '雷暴伴冰雹',
    99: '强雷暴伴冰雹',
  };

  static const String _ua =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';

  Future<String> _get(Uri uri, {String? referer}) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final HttpClientRequest request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, _ua);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (referer != null) {
        request.headers.set(HttpHeaders.refererHeader, referer);
      }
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
    final Future<List<String>> alertsFuture = _fetchAlerts();

    WeatherData base;
    try {
      base = await _fetchChinaWeather(
        lat,
        lon,
        const <String>[],
        deviceLocation,
      );
    } catch (_) {
      try {
        base = await _fetchOpenMeteo(
          lat,
          lon,
          const <String>[],
          deviceLocation,
        );
      } catch (_) {
        base = await _fetchWttr(
          lat,
          lon,
          const <String>[],
          deviceLocation,
        );
      }
    }

    final List<String> alerts = await alertsFuture.timeout(
      const Duration(seconds: 4),
      onTimeout: () => <String>[],
    );

    return WeatherData(
      temperature: base.temperature,
      feelsLike: base.feelsLike,
      description: base.description,
      city: base.city,
      alerts: alerts,
      updatedAt: base.updatedAt,
      deviceLocation: base.deviceLocation,
    );
  }

  Future<WeatherData> _fetchChinaWeather(
    double lat,
    double lon,
    List<String> alerts,
    bool deviceLocation,
  ) async {
    if (deviceLocation &&
        ((lat - defaultLatitude).abs() > 0.25 ||
            (lon - defaultLongitude).abs() > 0.25)) {
      throw const FormatException('位置不在南京');
    }

    final String body = await _get(
      Uri.parse('https://d1.weather.com.cn/sk_2d/101190101.html'),
      referer: 'https://www.weather.com.cn/',
    );
    final int start = body.indexOf('{');
    final int end = body.lastIndexOf('}');
    if (start < 0 || end <= start) throw const FormatException();
    final dynamic decoded = jsonDecode(body.substring(start, end + 1));
    if (decoded is! Map<String, dynamic>) throw const FormatException();

    final double temperature =
        double.tryParse(decoded['temp']?.toString() ?? '') ?? 0;
    final String weather = (decoded['weather'] ?? '天气').toString();
    final String wind = <String>[
      (decoded['WD'] ?? '').toString(),
      (decoded['WS'] ?? '').toString(),
    ].where((String part) => part.isNotEmpty).join(' ');

    return WeatherData(
      temperature: temperature,
      feelsLike: temperature,
      description: wind.isEmpty ? weather : '$weather · $wind',
      city: deviceLocation ? '当前位置' : defaultCity,
      alerts: alerts,
      updatedAt: DateTime.now(),
      deviceLocation: deviceLocation,
    );
  }

  Future<WeatherData> _fetchOpenMeteo(
    double lat,
    double lon,
    List<String> alerts,
    bool deviceLocation,
  ) async {
    final Uri uri = Uri.parse(
      'https://api.open-meteo.com/v1/forecast'
      '?latitude=${lat.toStringAsFixed(3)}'
      '&longitude=${lon.toStringAsFixed(3)}'
      '&current=temperature_2m,apparent_temperature,weather_code,wind_speed_10m'
      '&timezone=Asia%2FShanghai',
    );
    final dynamic decoded = jsonDecode(await _get(uri));
    if (decoded is! Map<String, dynamic>) throw const FormatException();
    final dynamic currentRaw = decoded['current'];
    if (currentRaw is! Map<String, dynamic>) throw const FormatException();

    final int code = int.tryParse(currentRaw['weather_code'].toString()) ?? -1;
    return WeatherData(
      temperature: (currentRaw['temperature_2m'] as num?)?.toDouble() ?? 0,
      feelsLike: (currentRaw['apparent_temperature'] as num?)?.toDouble() ?? 0,
      description: _weatherCodes[code] ?? '天气',
      city: deviceLocation ? '当前位置' : defaultCity,
      alerts: alerts,
      updatedAt: DateTime.now(),
      deviceLocation: deviceLocation,
    );
  }

  Future<WeatherData> _fetchWttr(
    double lat,
    double lon,
    List<String> alerts,
    bool deviceLocation,
  ) async {
    final Uri uri = Uri.parse(
      'https://wttr.in/${lat.toStringAsFixed(3)},${lon.toStringAsFixed(3)}'
      '?format=j1&lang=zh',
    );
    final dynamic decoded = jsonDecode(await _get(uri));
    if (decoded is! Map<String, dynamic>) throw const FormatException();
    final List<dynamic> currents =
        (decoded['current_condition'] as List<dynamic>?) ?? <dynamic>[];
    if (currents.isEmpty) throw const FormatException();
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
