import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'headless_web.dart';
import 'timetable_service.dart';

class WakeUpException implements Exception {
  WakeUpException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// WakeUp 课表导入：下载拾光仓库的适配脚本，在无头 WebView 中执行，
/// 解析分享口令并写入本地课表。
class WakeUpService {
  WakeUpService._();

  static final WakeUpService instance = WakeUpService._();

  static const String _scriptKey = 'wakeup_script_v1';
  static const List<String> _scriptUrls = <String>[
    'https://gitee.com/XingHeYuZhuan-gh/shiguang_warehouse/raw/main/resources/GLOBAL_TOOLS/wake_up.js',
    'https://raw.githubusercontent.com/XingHeYuZhuan/shiguang_warehouse/main/resources/GLOBAL_TOOLS/wake_up.js',
  ];

  static const List<int> _palette = <int>[
    0xFF4CAF50,
    0xFF2196F3,
    0xFFFF9800,
    0xFFF44336,
    0xFFE6B422,
    0xFFE91E63,
    0xFF00BCD4,
    0xFF3F51B5,
    0xFFAB47BC,
    0xFF009688,
    0xFF673AB7,
  ];

  Future<int> import(String shareText) async {
    final String key = _extractKey(shareText);
    if (key.isEmpty) throw WakeUpException('没有识别到分享口令');

    final String script = await _loadScript();
    final Completer<String> courses = Completer<String>();
    final Completer<String> config = Completer<String>();
    final Completer<void> done = Completer<void>();
    final Completer<String> failure = Completer<String>();

    await runHeadlessPage<void>(
      url: 'https://api.wakeup.fun/',
      timeout: const Duration(seconds: 70),
      action: (InAppWebViewController controller) async {
        // api.wakeup.fun 根路径会 302，先切到同源空白页，避免 CORS / 重定向导致
        // 适配脚本里的 fetch 失效。
        try {
          await controller.loadDataWithBaseURL(
            baseUrl: 'https://api.wakeup.fun/',
            data: '<!DOCTYPE html><html><head><meta charset="utf-8">'
                '</head><body></body></html>',
            mimeType: 'text/html',
            encoding: 'utf-8',
          );
          await Future<void>.delayed(const Duration(milliseconds: 600));
        } catch (_) {
          // 即便切换失败，仍尝试在当前页执行。
        }

        controller.addJavaScriptHandler(
          handlerName: 'wakeupBridge',
          callback: (List<dynamic> args) {
            final String method = args.isNotEmpty ? args[0].toString() : '';
            final String payload =
                args.length > 1 ? args[1].toString() : '';
            switch (method) {
              case 'courses':
                if (!courses.isCompleted) courses.complete(payload);
                break;
              case 'config':
                if (!config.isCompleted) config.complete(payload);
                break;
              case 'done':
                if (!done.isCompleted) done.complete();
                break;
              case 'error':
                if (!failure.isCompleted) failure.complete(payload);
                break;
            }
            return true;
          },
        );
        await Future<void>.delayed(const Duration(milliseconds: 150));

        // 传整段分享文本，让适配脚本自己提取口令，避免我们的正则误判。
        await controller.evaluateJavascript(source: _bridgeScript(shareText));
        await controller.evaluateJavascript(source: script);

        await Future.any(<Future<void>>[
          done.future,
          failure.future.then<void>((String message) {
            throw WakeUpException(message);
          }),
        ]).timeout(
          const Duration(seconds: 50),
          onTimeout: () => throw WakeUpException('WakeUp 响应超时，请稍后重试'),
        );
      },
    );

    if (!courses.isCompleted) {
      throw WakeUpException(
        failure.isCompleted ? await failure.future : '没有获取到课程数据',
      );
    }

    return _saveCourses(
      await courses.future,
      config.isCompleted ? await config.future : null,
    );
  }

  Future<int> _saveCourses(String coursesJson, String? configJson) async {
    final dynamic decoded = jsonDecode(coursesJson);
    if (decoded is! List) {
      throw WakeUpException('WakeUp 课程数据格式异常');
    }

    DateTime? startDate;
    int totalWeeks = 20;
    if (configJson != null && configJson.isNotEmpty) {
      try {
        final dynamic rawConfig = jsonDecode(configJson);
        if (rawConfig is Map) {
          final dynamic start = rawConfig['semesterStartDate'];
          if (start != null) {
            startDate = DateTime.tryParse(
              start.toString().replaceAll('/', '-'),
            );
          }
          final dynamic weeks = rawConfig['semesterTotalWeeks'];
          if (weeks is num) totalWeeks = weeks.toInt().clamp(1, 30);
        }
      } catch (_) {
        // 配置解析失败时使用默认学期长度。
      }
    }

    final List<Course> courses = <Course>[];
    for (final dynamic raw in decoded) {
      if (raw is! Map) continue;
      final Map<String, dynamic> item = raw.cast<String, dynamic>();
      final String name = (item['name'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      final dynamic startSection = item['startSection'];
      final dynamic endSection = item['endSection'];
      if (startSection is! num || endSection is! num) {
        // 自定义时间课程无法放入固定节次网格，跳过。
        continue;
      }

      final List<int> weeks = <int>[];
      final dynamic rawWeeks = item['weeks'];
      if (rawWeeks is List) {
        for (final dynamic week in rawWeeks) {
          if (week is num) weeks.add(week.toInt());
        }
      }

      courses.add(
        Course(
          name: name,
          teacher: (item['teacher'] ?? '').toString(),
          classroom: (item['position'] ?? item['classroom'] ?? '').toString(),
          dayOfWeek: ((item['day'] ?? item['dayOfWeek']) as num?)?.toInt() ?? 1,
          startSection: startSection.toInt().clamp(1, 11).toInt(),
          endSection: endSection.toInt().clamp(1, 11).toInt(),
          weeks: weeks,
          color: _palette[name.hashCode.abs() % _palette.length],
        ),
      );
    }

    if (courses.isEmpty) {
      throw WakeUpException('WakeUp 没有可导入的课程');
    }

    await TimetableService.instance.save(
      TimetableData(
        courses: courses,
        startDate: startDate,
        totalWeeks: totalWeeks,
      ),
    );
    return courses.length;
  }

  String _extractKey(String text) {
    final String input = text.trim();
    final RegExpMatch? labelled = RegExp(
      r'分享口令(?:为)?\s*[「“"]?\s*([A-Za-z0-9_-]{1,200})',
    ).firstMatch(input);
    if (labelled != null) return labelled.group(1)!;
    final RegExpMatch? quoted =
        RegExp(r'[「“"]\s*([A-Za-z0-9_-]{8,200})\s*[」”"]').firstMatch(input);
    if (quoted != null) return quoted.group(1)!;
    final Iterable<RegExpMatch> candidates =
        RegExp(r'[A-Za-z0-9_-]{8,200}').allMatches(input);
    if (candidates.isNotEmpty) return candidates.last.group(0)!;
    return '';
  }

  Future<String> _loadScript() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String url in _scriptUrls) {
      try {
        final String script = await _httpGet(url);
        if (script.contains('sharePath') && script.length > 1000) {
          await prefs.setString(_scriptKey, script);
          return script;
        }
      } catch (_) {
        // 尝试下一个源。
      }
    }
    final String? cached = prefs.getString(_scriptKey);
    if (cached != null && cached.isNotEmpty) return cached;
    throw WakeUpException('WakeUp 适配脚本下载失败，请检查网络后重试');
  }

  Future<String> _httpGet(String url) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final HttpClientRequest request = await client.getUrl(Uri.parse(url));
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36',
      );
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

  String _bridgeScript(String key) {
    final String encodedKey = jsonEncode(key);
    return '''
(function() {
  var key = $encodedKey;
  function call(method, payload) {
    try {
      return window.flutter_inappwebview.callHandler(
        'wakeupBridge', method, payload == null ? '' : String(payload)
      );
    } catch (e) {
      return Promise.resolve(false);
    }
  }
  window.AndroidBridge = {
    showToast: function(message) { call('toast', message); },
    notifyTaskCompletion: function() { call('done', ''); },
    saveImportedCourses: function(json) { return call('courses', json); },
    saveCourseConfig: function(json) { return call('config', json); },
    savePresetTimeSlots: function(json) { return call('times', json); },
    onImportFailed: function(message) { call('error', message); },
    showAlert: function(title, content) { call('error', content || title); },
    isPostForwardEnabled: false
  };
  window.AndroidBridgePromise = {
    showPrompt: function() { return Promise.resolve(key); },
    showAlert: function(title, content) {
      call('error', content || title || '导入失败');
      return Promise.resolve(true);
    },
    saveImportedCourses: function(json) {
      return window.AndroidBridge.saveImportedCourses(json);
    },
    saveCourseConfig: function(json) {
      return window.AndroidBridge.saveCourseConfig(json);
    },
    savePresetTimeSlots: function(json) {
      return window.AndroidBridge.savePresetTimeSlots(json);
    }
  };
  window.shiguangBridge = window.AndroidBridge;
  window.shiguangBridgePromise = window.AndroidBridgePromise;
})();
''';
  }
}
