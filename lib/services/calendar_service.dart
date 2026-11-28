import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'headless_web.dart';

class CalendarEntry {
  const CalendarEntry({
    required this.title,
    required this.url,
    required this.startYear,
  });

  final String title;
  final String url;
  final int startYear;

  /// 卡片 / 标题栏里用的短名称，例如「2025-2026 第一学期」。
  String get displayTitle {
    final String text = title.replaceAll(RegExp(r'\s+'), ' ').trim();
    final RegExpMatch? range =
        RegExp(r'(20\d{2})\s*[-—–~至]\s*(20\d{2})').firstMatch(text);
    final RegExpMatch? term =
        RegExp(r'第\s*([一二三四五六1-6])\s*学期').firstMatch(text);

    if (range != null) {
      final String start = range.group(1) ?? '$startYear';
      final String end = range.group(2) ?? '${startYear + 1}';
      final String termText = term != null ? ' 第${term.group(1)}学期' : '';
      return '$start-$end$termText';
    }
    if (text.isEmpty) return '$startYear-${startYear + 1} 学年';
    if (text.length > 14) return '${text.substring(0, 14)}…';
    return text;
  }
}

/// 校历抓取：不把校历当网页打开，而是从教务处页面里取出图片地址，
/// 交给 App 内的图片查看器展示（支持双指 / 双击缩放）。
class CalendarService {
  CalendarService._();

  static final CalendarService instance = CalendarService._();

  static const String indexUrl = 'https://jwc.njit.edu.cn/jxrl/xxxl.htm';

  static const String _linksJs = r"""
(function () {
  var out = [];
  var links = document.querySelectorAll('a[href]');
  for (var i = 0; i < links.length; i++) {
    var a = links[i];
    var text = ((a.innerText || a.textContent || '') + ' ' + (a.title || ''))
      .replace(/\s+/g, ' ').trim();
    var href = a.href || '';
    if (!href || href.indexOf('javascript') === 0) continue;
    if (!text) continue;
    out.push({ t: text.slice(0, 80), h: href });
  }
  return JSON.stringify(out);
})()
""";

  static const String _imagesJs = r"""
(function () {
  var out = [];
  var imgs = document.images;
  for (var i = 0; i < imgs.length; i++) {
    var img = imgs[i];
    var src = img.currentSrc || img.src || '';
    if (!src) continue;
    var w = img.naturalWidth || img.width || 0;
    var h = img.naturalHeight || img.height || 0;
    if (w >= 320 && h >= 200) out.push(src);
  }
  var all = document.querySelectorAll('*');
  var limit = Math.min(all.length, 4000);
  for (var j = 0; j < limit; j++) {
    var bg = '';
    try { bg = window.getComputedStyle(all[j]).backgroundImage || ''; } catch (e) { bg = ''; }
    var m = bg.match(/url\(["']?(.*?)["']?\)/);
    if (m && m[1] && m[1].indexOf('data:') !== 0) out.push(m[1]);
  }
  return JSON.stringify(out.filter(function (v, i, a) { return a.indexOf(v) === i; }));
})()
""";

  /// 当前学年起始年份，例如 2025 年 9 月 → 2025。
  static int currentAcademicStart() {
    final DateTime now = DateTime.now();
    return now.month >= 8 ? now.year : now.year - 1;
  }

  static CalendarEntry? pickDefault(List<CalendarEntry> entries) {
    if (entries.isEmpty) return null;
    final int start = currentAcademicStart();
    CalendarEntry best = entries.first;
    int bestScore = (best.startYear - start).abs();
    for (final CalendarEntry entry in entries) {
      final int score = (entry.startYear - start).abs();
      if (score < bestScore) {
        best = entry;
        bestScore = score;
      }
    }
    return best;
  }

  Future<List<CalendarEntry>> loadEntries() async {
    final String? raw = await runHeadlessPage<String>(
      url: indexUrl,
      timeout: const Duration(seconds: 35),
      action: (InAppWebViewController controller) async {
        await Future<void>.delayed(const Duration(milliseconds: 900));
        return _eval(controller, _linksJs);
      },
    );

    final List<CalendarEntry> entries = _parseEntries(raw);
    if (entries.isEmpty) {
      // 少数年份的校历把图片直接放在列表页。
      final List<String> images = await loadImagesFromPage(indexUrl);
      if (images.isNotEmpty) {
        final int start = currentAcademicStart();
        entries.add(
          CalendarEntry(
            title: '$start-${start + 1} 学年校历',
            url: indexUrl,
            startYear: start,
          ),
        );
      }
    }
    entries.sort((CalendarEntry a, CalendarEntry b) {
      final int byYear = b.startYear.compareTo(a.startYear);
      if (byYear != 0) return byYear;
      return a.title.compareTo(b.title);
    });
    return entries;
  }

  Future<List<String>> loadImages(CalendarEntry entry) async {
    if (_looksLikeImage(entry.url)) return <String>[entry.url];
    return loadImagesFromPage(entry.url);
  }

  /// 下载图片字节，用于保存到相册。
  Future<Uint8List?> downloadImage(String url) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..idleTimeout = const Duration(seconds: 5);
    try {
      final HttpClientRequest request = await client
          .getUrl(Uri.parse(url))
          .timeout(const Duration(seconds: 12));
      request.followRedirects = true;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
      );
      final HttpClientResponse response =
          await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != HttpStatus.ok) return null;
      final BytesBuilder builder = BytesBuilder(copy: false);
      await for (final List<int> chunk
          in response.timeout(const Duration(seconds: 20))) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<List<String>> loadImagesFromPage(String url) async {    final String? raw = await runHeadlessPage<String>(
      url: url,
      timeout: const Duration(seconds: 35),
      action: (InAppWebViewController controller) async {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        return _eval(controller, _imagesJs);
      },
    );
    return _parseImages(raw, baseUrl: url);
  }

  List<CalendarEntry> _parseEntries(String? raw) {
    final List<CalendarEntry> entries = <CalendarEntry>[];
    final Set<String> seen = <String>{};
    if (raw == null || raw.isEmpty) return entries;

    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return entries;
    }
    if (decoded is! List) return entries;

    final RegExp rangePattern = RegExp(r'(20\d{2})\s*[-—–~至]\s*(20\d{2})');
    final RegExp singlePattern = RegExp(r'(20\d{2})');

    for (final dynamic item in decoded) {
      if (item is! Map) continue;
      final String title = (item['t'] ?? '').toString().trim();
      final String url = (item['h'] ?? '').toString().trim();
      if (title.isEmpty || url.isEmpty) continue;
      if (url == indexUrl || !url.startsWith('http')) continue;

      int? year;
      final RegExpMatch? range = rangePattern.firstMatch(title);
      if (range != null) {
        year = int.tryParse(range.group(1) ?? '');
      }
      year ??= int.tryParse(singlePattern.firstMatch(title)?.group(1) ?? '');
      year ??= int.tryParse(
        RegExp(r'/(20\d{2})').firstMatch(url)?.group(1) ?? '',
      );

      final bool looksRelevant = title.contains('校历') ||
          title.contains('学年') ||
          title.contains('学期') ||
          year != null;
      if (!looksRelevant) continue;

      year ??= currentAcademicStart();
      final int startYear = year;
      if (seen.add(url)) {
        entries.add(
          CalendarEntry(
            title: title,
            url: url,
            startYear: startYear,
          ),
        );
      }
    }
    return entries;
  }

  List<String> _parseImages(String? raw, {required String baseUrl}) {
    final List<String> images = <String>[];
    if (raw == null || raw.isEmpty) return images;

    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return images;
    }
    if (decoded is! List) return images;

    final Uri base = Uri.tryParse(baseUrl) ?? Uri();
    for (final dynamic item in decoded) {
      String src = item.toString();
      if (src.isEmpty || src.startsWith('data:')) continue;
      if (src.startsWith('//')) src = 'https:$src';
      if (src.startsWith('/')) src = base.resolve(src).toString();
      if (!src.startsWith('http')) continue;
      final String lower = src.toLowerCase();
      if (lower.contains('logo') || lower.contains('icon')) continue;
      final bool imageLike = lower.contains('.jpg') ||
          lower.contains('.jpeg') ||
          lower.contains('.png') ||
          lower.contains('.webp') ||
          lower.contains('.gif') ||
          lower.contains('__local') ||
          lower.contains('jxrl');
      if (!imageLike) continue;
      if (!images.contains(src)) images.add(src);
    }
    return images;
  }

  bool _looksLikeImage(String url) {
    final String lower = url.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  Future<String?> _eval(
    InAppWebViewController controller,
    String source,
  ) async {
    try {
      final dynamic result = await controller.evaluateJavascript(source: source);
      if (result == null) return null;
      if (result is String) return result;
      return jsonEncode(result);
    } catch (_) {
      return null;
    }
  }
}
