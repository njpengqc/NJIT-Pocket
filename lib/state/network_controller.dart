import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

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

/// 通过探测信息门户的内网 / 外网地址判断当前网络环境，
/// 不需要 WiFi 名称权限，也能在 4G / 热点等场景下工作。
class NetworkController extends ChangeNotifier {
  static const String _intranetProbe = 'http://ehall.njit.edu.cn';
  static const String _extranetProbe = 'https://ehallsdp.njit.edu.cn';

  CampusNetwork _status = CampusNetwork.checking;
  DateTime? _checkedAt;
  bool _disposed = false;

  CampusNetwork get status => _status;

  DateTime? get checkedAt => _checkedAt;

  /// 是否处于校园网环境（决定加载内网还是外网地址）。
  bool get onCampus => _status == CampusNetwork.intranet;

  Future<void> refresh() async {
    if (_status != CampusNetwork.checking) {
      _status = CampusNetwork.checking;
      _notify();
    }
    final CampusNetwork result = await _probe();
    _status = result;
    _checkedAt = DateTime.now();
    _notify();
  }

  Future<CampusNetwork> _probe() async {
    if (await _reachable(_intranetProbe)) return CampusNetwork.intranet;
    if (await _reachable(_extranetProbe)) return CampusNetwork.extranet;
    return CampusNetwork.offline;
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
      // 只关心"能否连上"，不跟随跳转，避免 https 证书问题造成误判。
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, 'NJITPocket/1.0');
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

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
