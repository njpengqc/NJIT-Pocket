import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// 外部跳转、微信分享与剪贴板封装。
class LauncherService {
  const LauncherService._();

  static const MethodChannel _channel = MethodChannel('njit_pocket/native');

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

  /// 直接调用微信发送文本；未安装微信时返回 false。
  static Future<bool> shareToWeChat(String text) async {
    try {
      return await _channel.invokeMethod<bool>(
            'shareToWeChat',
            <String, dynamic>{'text': text},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// 打开系统分享面板。
  static Future<void> shareText(String text) async {
    try {
      await _channel.invokeMethod<bool>(
        'shareText',
        <String, dynamic>{'text': text},
      );
    } catch (_) {
      // ignore
    }
  }

  /// 直接打开微信客户端。
  static Future<bool> openWeChat() async {
    try {
      return await _channel.invokeMethod<bool>('openWeChat') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 尝试打开指定包名的应用；未安装返回 false。
  static Future<bool> openPackage(String packageName) async {
    try {
      return await _channel.invokeMethod<bool>(
            'openPackage',
            <String, dynamic>{'package': packageName},
          ) ??
          false;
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
