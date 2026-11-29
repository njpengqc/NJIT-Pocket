import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  static const String portalCalendarUrl =
      'https://ehallsdp.njit.edu.cn/appShow?appId=5632605728831874';
  static const String _cacheKey = 'calendar_entries_v1';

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

  static const String _enterJs = r"""
(function () {
  var el = document.getElementById('ampDetailEnter');
  if (el) { try { el.click(); return 'CLICKED'; } catch (e) {} }
  var nodes = document.querySelectorAll('div, button, a, span');
  for (var i = 0; i < nodes.length; i++) {
    var text = (nodes[i].innerText || '').trim();
    if (text === '进入服务' || text === '进入系统') {
      try { nodes[i].click(); return 'CLICKED'; } catch (e) {}
    }
  }
  return 'NO';
})()
""";

  static const String _imagesJs = r"""
(function () {
  var scopes = [];
  var selectors = [
    '.v_news_content', '#vsb_content', '.wp_articlecontent', '.news_content',
    '.article-content', '.article', '#content', '.content'
  ];
  for (var s = 0; s < selectors.length; s++) {
    var nodes = document.querySelectorAll(selectors[s]);
    for (var n = 0; n < nodes.length; n++) scopes.push(nodes[n]);
  }

  var source = [];
  if (scopes.length) {
    for (var i = 0; i < scopes.length; i++) {
      var imgs = scopes[i].querySelectorAll('img');
      for (var j = 0; j < imgs.length; j++) source.push(imgs[j]);
    }
  }
  if (!source.length) {
    for (var k = 0; k < document.images.length; k++) source.push(document.images[k]);
  }

  function usable(img) {
    var src = img.currentSrc || img.src || '';
    if (!src) return null;
    var w = img.naturalWidth || img.width || 0;
    var h = img.naturalHeight || img.height || 0;
    // 校历是一整张大幅图片，用尺寸和比例把 logo、图标、按钮图筛掉。
    if (w < 700 || h < 400) return null;
    var ratio = w / h;
    if (ratio < 0.35 || ratio > 3) return null;
    var lower = src.toLowerCase();
    if (/logo|icon|qrcode|avatar|banner|nav_|btn|arrow|weixin|wechat/.test(lower)) {
      return null;
    }
    var link = img.closest ? img.closest('a') : null;
    if (link && /\.(jpg|jpeg|png|webp)(\?|$)/i.test(link.href || '')) {
      src = link.href;
    }
    return { src: src, area: w * h };
  }

  var found = [];
  var seen = {};
  for (var p = 0; p < source.length; p++) {
    var item = usable(source[p]);
    if (!item || seen[item.src]) continue;
    seen[item.src] = 1;
    found.push(item);
  }
  found.sort(function (x, y) { return y.area - x.area; });
  if (!found.length) return '[]';
  // 只保留与最大图片面积接近的图，避免把横幅、装饰图一起取出来。
  var maxArea = found[0].area;
  var selected = found.filter(function (x) { return x.area >= maxArea * 0.45; }).slice(0, 5);
  return JSON.stringify(selected.map(function (x) { return x.src; }));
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

  Future<List<CalendarEntry>> loadEntries({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final List<CalendarEntry> cached = await _readCache();
      if (cached.isNotEmpty) return cached;
    }

    List<CalendarEntry> entries = await _scrapeJwcIndex();
    if (entries.isEmpty) entries = await _scrapePortalCalendar();

    entries.sort((CalendarEntry a, CalendarEntry b) {
      final int byYear = b.startYear.compareTo(a.startYear);
      if (byYear != 0) return byYear;
      return a.title.compareTo(b.title);
    });
    if (entries.isNotEmpty) await _writeCache(entries);
    return entries;
  }

  Future<List<CalendarEntry>> _scrapeJwcIndex() async {
    final String? raw = await runHeadlessPage<String>(
      url: indexUrl,
      timeout: const Duration(seconds: 35),
      action: (InAppWebViewController controller) async {
        await Future<void>.delayed(const Duration(milliseconds: 2200));
        await controller.evaluateJavascript(
          source: 'window.scrollTo(0, document.body.scrollHeight);',
        );
        await Future<void>.delayed(const Duration(milliseconds: 800));
        return _eval(controller, _linksJs);
      },
    );

    final List<CalendarEntry> entries = _parseEntries(raw);
    if (entries.isNotEmpty) return entries;

    final List<String> images = await loadImagesFromPage(indexUrl);
    if (images.isNotEmpty) {
      final int start = currentAcademicStart();
      return <CalendarEntry>[
        CalendarEntry(
          title: '$start-${start + 1} 学年校历',
          url: indexUrl,
          startYear: start,
        ),
      ];
    }
    return <CalendarEntry>[];
  }

  /// 门户里的「校历」应用；需要登录态，页面上通常会带学年选择。
  Future<List<CalendarEntry>> _scrapePortalCalendar() async {
    final String? raw = await runHeadlessPage<String>(
      url: portalCalendarUrl,
      timeout: const Duration(seconds: 50),
      action: (InAppWebViewController controller) async {
        await Future<void>.delayed(const Duration(milliseconds: 2500));
        await _eval(controller, _enterJs);
        await Future<void>.delayed(const Duration(milliseconds: 3000));
        return _eval(controller, _linksJs);
      },
    );

    final List<CalendarEntry> entries = _parseEntries(raw);
    if (entries.isNotEmpty) return entries;

    final List<String> images = await loadImagesFromPage(portalCalendarUrl);
    if (images.isNotEmpty) {
      final int start = currentAcademicStart();
      return <CalendarEntry>[
        CalendarEntry(title: '校历', url: portalCalendarUrl, startYear: start),
      ];
    }
    return <CalendarEntry>[];
  }

  Future<List<CalendarEntry>> _readCache() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return <CalendarEntry>[];
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! List) return <CalendarEntry>[];
      final List<CalendarEntry> result = <CalendarEntry>[];
      for (final dynamic item in decoded) {
        if (item is! Map) continue;
        final String url = (item['u'] ?? '').toString();
        if (url.isEmpty) continue;
        result.add(
          CalendarEntry(
            title: (item['t'] ?? '').toString(),
            url: url,
            startYear: int.tryParse((item['y'] ?? '').toString()) ??
                currentAcademicStart(),
          ),
        );
      }
      return result;
    } catch (_) {
      return <CalendarEntry>[];
    }
  }

  Future<void> _writeCache(List<CalendarEntry> entries) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode(
          entries
              .map((CalendarEntry e) => <String, dynamic>{
                    't': e.title,
                    'u': e.url,
                    'y': e.startYear,
                  })
              .toList(),
        ),
      );
    } catch (_) {
      // ignore
    }
  }

  Future<void> clearCache() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheKey);
    } catch (_) {
      // ignore
    }
  }

  Future<List<String>> loadImages(CalendarEntry entry) async {
    if (_looksLikeImage(entry.url)) return <String>[entry.url];
    return loadImagesFromPage(entry.url);
  }

  /// 下载图片字节；默认优先读本地缓存。
  Future<Uint8List?> downloadImage(
    String url, {
    bool useCache = true,
  }) async {
    final File file = await _cacheFile(url);
    if (useCache && await file.exists()) {
      try {
        return await file.readAsBytes();
      } catch (_) {
        // 缓存损坏，重新下载。
      }
    }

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
      final Uint8List bytes = builder.takeBytes();
      if (bytes.isNotEmpty) {
        try {
          await file.writeAsBytes(bytes, flush: true);
        } catch (_) {
          // 写缓存失败不影响显示。
        }
      }
      return bytes;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// 读取图片（优先缓存），供图片查看器使用。
  Future<Uint8List?> loadImageBytes(
    String url, {
    bool forceRefresh = false,
  }) {
    return downloadImage(url, useCache: !forceRefresh);
  }

  Future<File> _cacheFile(String url) async {
    final Directory dir = _cacheDir;
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}/${_cacheName(url)}');
  }

  Directory get _cacheDir =>
      Directory('${Directory.systemTemp.path}/njit_calendar_cache');

  String _cacheName(String url) {
    int hash = 0x811c9dc5;
    for (final int code in utf8.encode(url)) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return 'img_${hash.toRadixString(16)}.bin';
  }

  Future<int> cacheSizeBytes() async {
    try {
      if (!await _cacheDir.exists()) return 0;
      int total = 0;
      await for (final FileSystemEntity entity in _cacheDir.list()) {
        if (entity is File) total += await entity.length();
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  Future<void> clearImageCache() async {
    try {
      if (await _cacheDir.exists()) {
        await _cacheDir.delete(recursive: true);
      }
    } catch (_) {
      // ignore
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
