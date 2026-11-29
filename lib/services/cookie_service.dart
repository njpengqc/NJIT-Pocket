import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// 登录态与系统能力。
///
/// App 内所有站点共用同一个 WebView Cookie 容器，因此在信息门户登录后，
/// 其他依赖单点登录的页面通常无需再次输入账号。Cookie 由系统 WebView
/// 落盘保存，重启 App 后仍然有效；只有用户主动"清除登录数据"时才会清空。
class CookieService {
  const CookieService._();

  static const MethodChannel _channel = MethodChannel('njit_pocket/native');

  /// 通知系统 WebView 立刻把 Cookie 写入磁盘，避免 App 被杀死后丢登录态。
  static Future<void> flush() async {
    try {
      await _channel.invokeMethod<bool>('flushCookies');
    } catch (_) {
      // iOS 等平台没有这个通道，忽略。
    }
  }

  /// 当前是否通过 VPN 连接（例如学校 VPN / 校园网客户端）。
  static Future<bool> isVpnActive() async {
    try {
      return await _channel.invokeMethod<bool>('isVpnActive') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 当前连接的 WiFi 名称；未连 WiFi 或系统隐藏 SSID 时返回空串。
  static Future<String> wifiSsid() async {
    try {
      return await _channel.invokeMethod<String>('wifiSsid') ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> clearLoginData() async {
    await CookieManager.instance().deleteAllCookies();
    await WebStorageManager.instance().deleteAllData();
    await flush();
  }
}
