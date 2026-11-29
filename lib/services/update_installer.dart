import 'dart:io';

import 'package:flutter/services.dart';

/// 下载 APK 并调用系统安装器。
class UpdateInstaller {
  const UpdateInstaller._();

  static const MethodChannel _channel = MethodChannel('njit_pocket/native');

  static Future<String> download(
    String url, {
    void Function(int received, int total)? onProgress,
  }) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final HttpClientRequest request = await client.getUrl(Uri.parse(url));
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
      );
      request.followRedirects = true;
      final HttpClientResponse response =
          await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode}');
      }

      final File file = File(
        '${Directory.systemTemp.path}/njit_pocket_update.apk',
      );
      if (await file.exists()) await file.delete();
      final IOSink sink = file.openWrite();
      int received = 0;
      final int total = response.contentLength;
      try {
        await for (final List<int> chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
      if (received < 1024) {
        throw HttpException('下载文件不完整');
      }
      return file.path;
    } finally {
      client.close(force: true);
    }
  }

  static Future<String> install(String path) async {
    try {
      return await _channel.invokeMethod<String>(
            'installApk',
            <String, dynamic>{'path': path},
          ) ??
          'failed';
    } catch (_) {
      return 'failed';
    }
  }
}
