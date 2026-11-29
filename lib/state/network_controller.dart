import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/cookie_service.dart';

/// 当前所处的网络环境。
enum CampusNetwork {
  checking,
  intranet,
  extranet,
  offline;

  String get label {
    switch (this) {
      case CampusNetwork.checking:
        return '正在检测网络';
      case CampusNetwork.intranet:
        return '校园网 · 内网';
      case CampusNetwork.extranet:
        return '校外网络';
      case CampusNetwork.offline:
        return '网络不可用';
    }
  }
}

/// 用户对网络判断的手动覆盖。
enum NetworkPreference {
  auto('自动判断'),
  intranet('强制内网'),
  extranet('强制外网');

  const NetworkPreference(this.label);

  final String label;
}

/// 判断当前是否处于校园网。
///
/// 不再依赖 DNS：学校 DNS 在校内可能返回公网地址，在校外也可能返回缓存，
/// 这正是之前「校内被识别成校外」的原因。
/// 现在的顺序：
/// 1. 手动覆盖（设置页可选）；
/// 2. WiFi 名称是 NJIT / NJIT-WiFi；
/// 3. 教务内网地址真实可达（能拿到教务登录页 / 跳转统一身份认证）；
/// 4. 校外门户是否可达；
/// 5. 都不可用则视为断网。
class NetworkController extends ChangeNotifier {
  static const String _prefKey = 'network_preference';

  static const String _extranetProbe = 'https://ehallsdp.njit.edu.cn';
  static const String _jwglProbe =
      'http://jwjxnew.njit.edu.cn/jwglxt/xtgl/login_slogin.html';

  CampusNetwork _status = CampusNetwork.checking;
  NetworkPreference _preference = NetworkPreference.auto;
  String? _detail;
  String _wifiSsid = '';
  bool _vpnActive = false;
  DateTime? _checkedAt;
  bool _disposed = false;
  CampusNetwork? _pendingStatus;
  int _pendingCount = 0;

  CampusNetwork get status => _status;

  NetworkPreference get preference => _preference;

  bool get isManual => _preference != NetworkPreference.auto;

  String? get detail => _detail;

  /// 最近一次检测到的 WiFi 名称，未连接 WiFi 时为空串。
  String get wifiSsid => _wifiSsid;

  DateTime? get checkedAt => _checkedAt;

  bool get isVpnActive => _vpnActive;

  /// 是否处于校园网环境（决定加载内网还是外网地址）。
  bool get onCampus => _status == CampusNetwork.intranet;

  Future<void> loadPreference() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? stored = prefs.getString(_prefKey);
      _preference = stored == null
          ? NetworkPreference.auto
          : _decodePreference(stored);
    } catch (_) {
      // 读取失败时保持自动判断。
    }
    _notify();
  }

  Future<void> setPreference(NetworkPreference value) async {
    _preference = value;
    _notify();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, value.name);
    } catch (_) {
      // 忽略持久化失败。
    }
    await refresh(force: true);
  }

  Future<void> refresh({bool force = false}) async {
    final CampusNetwork result = await _probe();
    if (force || _status == CampusNetwork.checking) {
      _status = result;
      _pendingStatus = null;
      _pendingCount = 0;
    } else if (result == _status) {
      _pendingStatus = null;
      _pendingCount = 0;
    } else if (result == _pendingStatus) {
      _pendingCount++;
      // 校园网探测偶尔会超时，连续两次都不同才真正切换，避免状态来回跳。
      if (_pendingCount >= 2) {
        _status = result;
        _pendingStatus = null;
        _pendingCount = 0;
      }
    } else {
      _pendingStatus = result;
      _pendingCount = 1;
    }
    _checkedAt = DateTime.now();
    _notify();
  }

  Future<CampusNetwork> _probe() async {
    switch (_preference) {
      case NetworkPreference.intranet:
        _detail = '已手动指定为校园内网';
        return CampusNetwork.intranet;
      case NetworkPreference.extranet:
        _detail = '已手动指定为校外网络';
        return CampusNetwork.extranet;
      case NetworkPreference.auto:
        break;
    }

    // 校园 WiFi 是最直接的判断：即便还没完成 Portal 认证，
    // 也应该按校内环境处理，后续页面会自行跳转认证。
    _wifiSsid = await CookieService.wifiSsid();
    if (_isCampusWifi(_wifiSsid)) {
      _detail = '已连接校园 WiFi「$_wifiSsid」';
      return CampusNetwork.intranet;
    }

    // 真实访问教务登录页，不依赖 DNS 解析结果。
    // 校外直连会超时；校园网 / VPN 会返回教务页或 302 到统一身份认证。
    bool intranet = false;
    for (int attempt = 0; attempt < 2 && !intranet; attempt++) {
      intranet = await _probeJwgl();
      if (!intranet) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    if (intranet) {
      _vpnActive = await CookieService.isVpnActive();
      _detail = _vpnActive
          ? 'VPN 已连接，教务内网地址可达'
          : '教务内网地址可达，判定为校园网';
      return CampusNetwork.intranet;
    }

    _vpnActive = await CookieService.isVpnActive();
    if (await _reachable(_extranetProbe)) {
      _detail = _vpnActive
          ? 'VPN 已连接，但校园内网不可达，使用校外门户'
          : '校外网络，使用 WebVPN 访问教务';
      return CampusNetwork.extranet;
    }

    _detail = '无法连接学校服务器，请检查网络';
    return CampusNetwork.offline;
  }

  /// 是否为学校校园 WiFi（NJIT / NJIT-WiFi，含带后缀的变体）。
  bool _isCampusWifi(String ssid) {
    final String normalized = ssid
        .trim()
        .toLowerCase()
        .replaceAll('_', '-')
        .replaceAll(' ', '');
    if (normalized.isEmpty) return false;
    return normalized == 'njit' ||
        normalized == 'njit-wifi' ||
        normalized.startsWith('njit-wifi-');
  }

  /// 教务登录页是否真的返回了学校内容。
  /// 只看 HTTP 状态码不够：酒店 / 机场 WiFi 的认证页也会返回 200。
  Future<bool> _probeJwgl() async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..idleTimeout = const Duration(seconds: 2);
    try {
      final HttpClientRequest request = await client
          .getUrl(Uri.parse(_jwglProbe))
          .timeout(const Duration(seconds: 5));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, 'NJITPocket/1.1');
      final HttpClientResponse response = await request
          .close()
          .timeout(const Duration(seconds: 6));
      final int status = response.statusCode;
      if (status < 200 || status >= 400) {
        await response.drain<void>().timeout(const Duration(seconds: 2));
        return false;
      }

      final String location =
          response.headers.value(HttpHeaders.locationHeader) ?? '';
      if (location.contains('njit.edu.cn') ||
          location.contains('authserver')) {
        await response.drain<void>().timeout(const Duration(seconds: 2));
        return true;
      }

      final String body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 5));
      final String text = body.toLowerCase();
      return text.contains('jwglxt') ||
          text.contains('统一身份认证') ||
          text.contains('authserver');
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> _reachable(String url) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..idleTimeout = const Duration(seconds: 2);
    try {
      final Uri uri = Uri.parse(url);
      final HttpClientRequest request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 5));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, 'NJITPocket/1.1');
      final HttpClientResponse response = await request
          .close()
          .timeout(const Duration(seconds: 6));
      await response.drain<void>().timeout(const Duration(seconds: 3));
      return response.statusCode > 0 && response.statusCode < 500;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  NetworkPreference _decodePreference(String? raw) {
    switch (raw) {
      case 'intranet':
        return NetworkPreference.intranet;
      case 'extranet':
        return NetworkPreference.extranet;
      default:
        return NetworkPreference.auto;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
