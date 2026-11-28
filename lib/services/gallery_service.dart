import 'dart:typed_data';

import 'package:flutter/services.dart';

/// 通过原生 MediaStore 把图片写入相册（Android 10+ 不需要权限）。
class GalleryService {
  const GalleryService._();

  static const MethodChannel _channel = MethodChannel('njit_pocket/native');

  static Future<void> saveImageBytes({
    required Uint8List bytes,
    required String name,
    String mime = 'image/png',
  }) async {
    await _channel.invokeMethod<bool>('saveImageToGallery', <String, dynamic>{
      'bytes': bytes,
      'name': name,
      'mime': mime,
    });
  }
}
