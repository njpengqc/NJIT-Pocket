import 'dart:convert';
import 'dart:io';

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.pageUrl,
    required this.apkUrl,
    this.apkSize,
    this.isPrerelease = false,
  });

  final String version;
  final String notes;
  final String pageUrl;
  final String? apkUrl;
  final int? apkSize;
  final bool isPrerelease;
}

class MirrorResult {
  const MirrorResult({
    required this.name,
    required this.url,
    this.latencyMs,
  });

  final String name;
  final String url;
  final int? latencyMs;

  bool get available => latencyMs != null;
}

/// 更新检查：GitHub Release + 国内镜像测速，自动选择最快镜像。
class UpdateService {
  UpdateService._();

  static final UpdateService instance = UpdateService._();

  static const String _releasesApi =
      'https://api.github.com/repos/njpengqc/NJIT-Pocket/releases?per_page=30';

  static const List<(String, String)> _mirrors = <(String, String)>[
    ('官方 GitHub', ''),
    ('ghproxy.net', 'https://ghproxy.net/'),
    ('gh-proxy.com', 'https://gh-proxy.com/'),
    ('ghfast.top', 'https://ghfast.top/'),
  ];

  static const String _ua =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';

  Future<UpdateInfo?> fetchLatest({bool includePrerelease = false}) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final HttpClientRequest request =
          await client.getUrl(Uri.parse(_releasesApi));
      request.headers.set(HttpHeaders.userAgentHeader, _ua);
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      final HttpClientResponse response =
          await request.close().timeout(const Duration(seconds: 12));
      if (response.statusCode != HttpStatus.ok) return null;
      final dynamic decoded =
          jsonDecode(await response.transform(utf8.decoder).join());
      if (decoded is! List) return null;

      for (final dynamic raw in decoded) {
        if (raw is! Map) continue;
        if (raw['draft'] == true) continue;
        if (!includePrerelease && raw['prerelease'] == true) continue;
        return _parseRelease(raw.cast<String, dynamic>());
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  UpdateInfo _parseRelease(Map<String, dynamic> decoded) {
    String? apkUrl;
    int? apkSize;
    final dynamic assets = decoded['assets'];
    if (assets is List) {
      for (final dynamic asset in assets) {
        if (asset is! Map) continue;
        final String name = (asset['name'] ?? '').toString();
        if (name.toLowerCase().endsWith('.apk')) {
          apkUrl = (asset['browser_download_url'] ?? '').toString();
          apkSize = (asset['size'] as num?)?.toInt();
          if (apkUrl.isNotEmpty) break;
        }
      }
    }

    return UpdateInfo(
      version: (decoded['tag_name'] ?? decoded['name'] ?? '')
          .toString()
          .replaceFirst(RegExp(r'^[vV]'), ''),
      notes: (decoded['body'] ?? '').toString(),
      pageUrl: (decoded['html_url'] ?? '').toString(),
      apkUrl: apkUrl,
      apkSize: apkSize,
      isPrerelease: decoded['prerelease'] == true,
    );
  }

  bool isNewer(String latest, String current) {
    List<int> parse(String value) => value
        .split(RegExp(r'[^0-9]'))
        .where((String part) => part.isNotEmpty)
        .map(int.parse)
        .toList();
    final List<int> a = parse(latest);
    final List<int> b = parse(current);
    final int length = a.length > b.length ? a.length : b.length;
    for (int i = 0; i < length; i++) {
      final int x = i < a.length ? a[i] : 0;
      final int y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  /// 测速并返回按延迟排序的镜像列表。
  Future<List<MirrorResult>> testMirrors(String url) async {
    final List<MirrorResult> results = await Future.wait(
      _mirrors.map((entry) {
        final String base = entry.$2;
        final String target = base.isEmpty ? url : '$base$url';
        return _test(entry.$1, target);
      }),
    );
    results.sort((MirrorResult a, MirrorResult b) {
      if (a.latencyMs == null && b.latencyMs == null) return 0;
      if (a.latencyMs == null) return 1;
      if (b.latencyMs == null) return -1;
      return a.latencyMs!.compareTo(b.latencyMs!);
    });
    return results;
  }

  Future<MirrorResult> _test(String name, String url) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4);
    final Stopwatch stopwatch = Stopwatch()..start();
    try {
      final HttpClientRequest request = await client.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.userAgentHeader, _ua);
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
      final HttpClientResponse response =
          await request.close().timeout(const Duration(seconds: 6));
      await response.drain<void>().timeout(const Duration(seconds: 6));
      stopwatch.stop();
      if (response.statusCode == HttpStatus.ok ||
          response.statusCode == HttpStatus.partialContent ||
          response.statusCode == HttpStatus.movedPermanently ||
          response.statusCode == HttpStatus.found) {
        return MirrorResult(
          name: name,
          url: url,
          latencyMs: stopwatch.elapsedMilliseconds,
        );
      }
      return MirrorResult(name: name, url: url);
    } catch (_) {
      return MirrorResult(name: name, url: url);
    } finally {
      client.close(force: true);
    }
  }
}
