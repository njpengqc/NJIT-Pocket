import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// 登录态管理。
///
/// App 内所有站点共用同一个 WebView Cookie 容器，因此在信息门户登录后，
/// 其他依赖单点登录的页面通常无需再次输入账号。Cookie 由系统 WebView
/// 落盘保存，重启 App 后仍然有效；只有用户主动"清除登录数据"时才会清空。
class CookieService {
  const CookieService._();

  static Future<void> clearLoginData() async {
    await CookieManager.instance().deleteAllCookies();
    await WebStorageManager.instance().deleteAllData();
  }
}
