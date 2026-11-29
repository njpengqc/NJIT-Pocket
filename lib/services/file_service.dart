import 'package:flutter/services.dart';

/// 通过系统文件选择器读取文本文件。
class FileService {
  const FileService._();

  static const MethodChannel _channel = MethodChannel('njit_pocket/native');

  static Future<String?> pickJsonFile() async {
    try {
      return await _channel.invokeMethod<String>('pickJsonFile');
    } catch (_) {
      return null;
    }
  }
}
