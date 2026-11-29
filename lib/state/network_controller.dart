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
/// 关键点：**不能再以"能否访问 ehall"作为内网依据**——信息门户在校外也能打开，
/// 会把 4G/5G 和其他 WiFi 全部误判成内网。
/// 现在的判断顺序：
/// 1. 手动覆盖（设置页可选）；
/// 2. 校园内网域名是否解析到私有地址（10/8、172.16/12、192.168/16 等）；
/// 3. 外网门户是否可达；
/// 4. 都不可用则视为断网。
class NetworkController extends ChangeNotifier {
  static const String _prefKey = 'network_preference';

  static const List<String> _intranetHosts = <String>[
    'ehall.njit.edu.cn',
    'jwjxnew.njit.edu.cn',
  ];
  static const String _extranetProbe = 'https://ehallsdp.njit.edu.cn';
  static const String _jwglProbe =
      'http://jwjxnew.njit.edu.cn/jwglxt/xtgl/login_slogin.html';

  CampusNetwork _status = CampusNetwork.checking;
  NetworkPreference _preference = NetworkPreference.auto;
  String? _detail;
  bool _vpnActive = false;
  DateTime? _checkedAt;
  bool _disposed = false;

  CampusNetwork get status => _status;

  NetworkPreference get preference => _preference;

  bool get isManual => _preference != NetworkPreference.auto;

  String? get detail => _detail;

  DateTime? get checkedAt => _checkedAt;

  bool get isVpnActive => _vpnActive;

  /// 是否处于校园网环境（决定加载内网还是外网地址）。
  bool get onCampus => _status == CampusNetwork.intranet;

  Future<void> loadPreference() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? stored = prefs.getString(_prefKey);
      if (stored == null) {
        // 首次启动默认按校园内网处理，避免初始化阶段误判为校外。
        _preference = NetworkPreference.intranet;
        await prefs.setString(_prefKey, NetworkPreference.intranet.name);
      } else {
        _preference = _decodePreference(stored);
      }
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
    await refresh();
  }

  Future<void> refresh() async {
    if (_status != CampusNetwork.checking) {
      _status = CampusNetwork.checking;
      _detail = '正在检测网络…';
      _notify();
    }
    _status = await _probe();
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

    for (final String host in _intranetHosts) {
      final InternetAddress? address = await _resolvePrivate(host);
      if (address != null) {
        _detail = '$host 解析到内网地址 ${address.address}';
        return CampusNetwork.intranet;
      }
    }

    // 通过 VPN 连接校园网时，DNS 不一定返回私有地址，
    // 改为直接探测只在校园网内可达的教务地址。
    _vpnActive = await CookieService.isVpnActive();
    if (_vpnActive && await _reachable(_jwglProbe)) {
      _detail = '检测到 VPN，且教务内网地址可达';
      return CampusNetwork.intranet;
    }

    if (await _reachable(_extranetProbe)) {
      _detail = _vpnActive
          ? 'VPN 已连接，但未检测到校园内网，使用外网门户'
          : '未检测到校园内网，使用外网门户 ehallsdp.njit.edu.cn';
      return CampusNetwork.extranet;
    }

    _detail = '无法连接学校服务器，请检查网络';
    return CampusNetwork.offline;
  }

  /// 只有解析到私有地址才算内网；公网可访问的信息门户不再作为依据。
  Future<InternetAddress?> _resolvePrivate(String host) async {
    try {
      final List<InternetAddress> addresses = await InternetAddress.lookup(
        host,
        type: InternetAddressType.any,
      ).timeout(const Duration(seconds: 5));
      for (final InternetAddress address in addresses) {
        if (_isPrivate(address)) return address;
      }
    } catch (_) {
      // DNS 失败说明不在校园网。
    }
    return null;
  }

  bool _isPrivate(InternetAddress address) {
    final List<int> bytes = address.rawAddress;
    if (bytes.length == 4) {
      return bytes[0] == 10 ||
          (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
          (bytes[0] == 192 && bytes[1] == 168) ||
          bytes[0] == 127 ||
          (bytes[0] == 169 && bytes[1] == 254);
    }
    if (bytes.length == 16) {
      // fc00::/7 唯一本地地址
      return (bytes[0] & 0xfe) == 0xfc;
    }
    return false;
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
