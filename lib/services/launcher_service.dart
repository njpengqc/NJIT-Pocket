import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// 外部跳转与剪贴板封装。
class LauncherService {
  const LauncherService._();

  /// 用系统浏览器 / 对应 App 打开链接，失败返回 false。
  static Future<bool> openExternal(String rawUrl) async {
    final Uri? uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || rawUrl.trim().isEmpty) return false;
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return await launchUrl(uri);
    } catch (_) {
      return false;
    }
  }

  /// 复制文本并给出提示。
  static Future<void> copy(
    BuildContext context,
    String text, {
    String message = '已复制到剪贴板',
  }) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }
}
