import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/cookie_service.dart';
import '../services/portal_service.dart';

enum AuthStatus { unknown, loggedOut, loggedIn, working }

/// 信息门户登录状态。密码只在登录时使用一次，不会被保存。
class AuthController extends ChangeNotifier {
  static const String _userKey = 'portal_username';

  AuthStatus _status = AuthStatus.unknown;
  String? _username;
  String? _message;
  bool _disposed = false;

  AuthStatus get status => _status;

  String? get username => _username;

  String? get message => _message;

  bool get isLoggedIn => _status == AuthStatus.loggedIn;

  bool get isBusy => _status == AuthStatus.working;

  Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      _username = prefs.getString(_userKey);
    } catch (_) {
      // ignore
    }
    _notify();
  }

  Future<bool> checkSession() async {
    _status = AuthStatus.working;
    _message = null;
    _notify();

    final bool ok = await PortalService.instance.isLoggedIn();
    _status = ok ? AuthStatus.loggedIn : AuthStatus.loggedOut;
    _message = ok ? null : '未登录信息门户';
    _notify();
    return ok;
  }

  Future<PortalLoginOutcome> login(String username, String password) async {
    _status = AuthStatus.working;
    _message = null;
    _notify();

    final PortalLoginResult result =
        await PortalService.instance.login(username, password);

    switch (result.outcome) {
      case PortalLoginOutcome.success:
        _status = AuthStatus.loggedIn;
        _username = username;
        _message = null;
        await _persistUsername(username);
        break;
      case PortalLoginOutcome.needCaptcha:
      case PortalLoginOutcome.needManual:
        _status = AuthStatus.loggedOut;
        _message = result.message;
        break;
      case PortalLoginOutcome.failed:
        _status = AuthStatus.loggedOut;
        _message = result.message ?? '登录失败，请稍后重试';
        break;
    }
    _notify();
    return result.outcome;
  }

  /// 用户在应用内网页里手动完成登录后调用。
  void markLoggedIn({String? username}) {
    _status = AuthStatus.loggedIn;
    _message = null;
    if (username != null && username.isNotEmpty) {
      _username = username;
      _persistUsername(username);
    }
    _notify();
  }

  Future<void> logout() async {
    await CookieService.clearLoginData();
    _status = AuthStatus.loggedOut;
    _message = '已退出登录';
    _notify();
  }

  Future<void> _persistUsername(String username) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userKey, username);
    } catch (_) {
      // ignore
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
