import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/cookie_service.dart';
import '../services/credential_store.dart';
import '../services/portal_service.dart';

enum AuthStatus { unknown, loggedOut, loggedIn, working }

/// 信息门户登录状态。
///
/// 登录分两步：先启动一个后台会话读取学校登录页（顺带取验证码），
/// 再由用户确认后提交。密码可保存在系统安全存储里，用于下次自动登录。
class AuthController extends ChangeNotifier {
  static const String _userKey = 'portal_username';

  AuthStatus _status = AuthStatus.unknown;
  String? _username;
  String? _message;
  Uint8List? _captcha;
  bool _busy = false;
  PortalLoginSession? _session;
  bool _intranetLoggedIn = false;
  bool _externalLoggedIn = false;
  bool _sessionExpired = false;
  bool _disposed = false;

  AuthStatus get status => _status;

  String? get username => _username;

  String? get message => _message;

  Uint8List? get captchaImage => _captcha;

  bool get isLoggedIn => _status == AuthStatus.loggedIn;

  bool get isIntranetLoggedIn => _intranetLoggedIn;

  bool get isExternalLoggedIn => _externalLoggedIn;

  bool get sessionExpired => _sessionExpired;

  bool get isBusy => _busy;

  Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      _username = prefs.getString(_userKey);
    } catch (_) {
      // ignore
    }
    final SavedCredential? saved = await CredentialStore.read();
    if (saved != null) _username = saved.username;
    _notify();
  }

  /// 启动时调用：Cookie 还有效就恢复登录，否则用已保存的密码自动登录一次。
  Future<void> ensureSession({bool intranet = false}) async {    if (_status == AuthStatus.loggedIn) return;

    _status = AuthStatus.working;
    _notify();

    final bool alive = await PortalService.instance.isLoggedIn(
      intranet: intranet,
    );
    if (alive) {
      _status = AuthStatus.loggedIn;
      // 恢复登录态时同步记录当前网络，否则进入教务时会被误判为未登录，
      // 再次弹出登录页。
      _intranetLoggedIn = intranet;
      _externalLoggedIn = !intranet;
      _sessionExpired = false;
      _notify();
      return;
    }

    final SavedCredential? saved = await CredentialStore.read();
    if (saved == null) {
      _status = AuthStatus.loggedOut;
      _notify();
      return;
    }

    final PortalLoginOutcome outcome = await login(
      saved.username,
      saved.password,
      remember: true,
      intranet: intranet,
    );
    if (outcome != PortalLoginOutcome.success) {
      await _session?.dispose();
      _session = null;
      _captcha = null;
      _status = AuthStatus.loggedOut;
      _message = outcome == PortalLoginOutcome.needCaptcha
          ? '需要验证码，请手动登录一次'
          : '自动登录失败，请手动登录';
      _notify();
    }
  }

  Future<void> ensureForNetwork(bool intranet) async {
    if (!isLoggedIn || _busy) return;
    if (intranet ? _intranetLoggedIn : _externalLoggedIn) return;

    final SavedCredential? saved = await CredentialStore.read();
    if (saved == null) {
      _status = AuthStatus.loggedOut;
      _intranetLoggedIn = false;
      _externalLoggedIn = false;
      _message = '网络环境已切换，请重新登录信息门户';
      _notify();
      return;
    }
    await login(
      saved.username,
      saved.password,
      remember: true,
      intranet: intranet,
    );
  }

  Future<bool> checkSession() async {
    final bool wasLoggedIn = _status == AuthStatus.loggedIn;
    _busy = true;
    _notify();
    final bool ok = await PortalService.instance.isLoggedIn(
      intranet: _intranetLoggedIn,
    );
    if (ok) {
      await _session?.dispose();
      _session = null;
      _captcha = null;
    }
    _status = ok ? AuthStatus.loggedIn : AuthStatus.loggedOut;
    if (ok) {
      _sessionExpired = false;
      _message = null;
    } else if (wasLoggedIn) {
      _sessionExpired = true;
      _intranetLoggedIn = false;
      _externalLoggedIn = false;
      _message = '登录已过期，请重新登录';
    }
    _busy = false;
    _notify();
    return ok;
  }

  /// [captcha] 为空时先取验证码；有验证码时直接提交。
  Future<PortalLoginOutcome> login(
    String username,
    String password, {
    String? captcha,
    bool remember = true,
    bool intranet = false,
  }) async {
    if (_busy) return PortalLoginOutcome.needManual;

    _busy = true;
    _message = null;
    _notify();

    try {
      if (_session == null || !_session!.isReady) {
        await _session?.dispose();
        final PortalLoginSession session = PortalLoginSession();
        _session = session;

        final bool started = await session.start(
          url: PortalService.portalUrlFor(intranet),
        );
        if (!started) {
          await session.dispose();
          _session = null;
          _status = AuthStatus.loggedOut;
          _message = '无法打开信息门户，请检查网络';
          return PortalLoginOutcome.failed;
        }

        final PortalPageState? state = await session.readState();
        if (state != null && !state.isLoginPage) {
          await _completeSuccess(username, password, remember, intranet);
          return PortalLoginOutcome.success;
        }

        final Uint8List? bytes = await session.captchaBytes();
        _captcha = bytes;
        if (bytes != null && (captcha == null || captcha.isEmpty)) {
          _status = AuthStatus.loggedOut;
          _message = '请输入验证码';
          return PortalLoginOutcome.needCaptcha;
        }
        if (bytes == null && state?.hasCaptcha == true) {
          _status = AuthStatus.loggedOut;
          _message = '验证码无法自动获取，请改用网页登录';
          return PortalLoginOutcome.needManual;
        }
      }

      final PortalLoginOutcome outcome = await _session!.submit(
        username: username,
        password: password,
        captcha: captcha,
      );

      switch (outcome) {
        case PortalLoginOutcome.success:
          await _completeSuccess(username, password, remember, intranet);
          break;
        case PortalLoginOutcome.needCaptcha:
          final Uint8List? refreshed = await _session!.captchaBytes();
          _captcha = refreshed;
          _status = AuthStatus.loggedOut;
          if (refreshed == null) {
            _message = '验证码无法自动获取，请改用网页登录';
            return PortalLoginOutcome.needManual;
          }
          _message = '登录未成功，请检查账号密码或重新输入验证码';
          break;
        case PortalLoginOutcome.needManual:
          _status = AuthStatus.loggedOut;
          _message = '登录未完成，请检查账号密码，或使用网页登录';
          break;
        case PortalLoginOutcome.failed:
          _status = AuthStatus.loggedOut;
          _message = '登录失败，请稍后重试';
          break;
      }
      return outcome;
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<Uint8List?> refreshCaptcha() async {
    final Uint8List? bytes = await _session?.refreshCaptcha();
    _captcha = bytes;
    _notify();
    return bytes;
  }

  Future<void> saveCredential(String username, String password) async {
    _username = username;
    await CredentialStore.save(username, password);
    await _persistUsername(username);
    _notify();
  }

  /// 用户在应用内网页里手动完成登录后调用。
  void markLoggedIn({String? username, bool intranet = false}) {
    _status = AuthStatus.loggedIn;
    _intranetLoggedIn = intranet;
    _externalLoggedIn = !intranet;
    _sessionExpired = false;
    _message = null;
    if (username != null && username.isNotEmpty) {
      _username = username;
      _persistUsername(username);
    }
    _notify();
  }

  Future<void> cancelLogin() async {
    await _session?.dispose();
    _session = null;
    _captcha = null;
    if (!isLoggedIn) _status = AuthStatus.loggedOut;
    _notify();
  }

  Future<void> logout() async {
    await _session?.dispose();
    _session = null;
    _captcha = null;
    await CookieService.clearLoginData();
    await CredentialStore.clear();
    _status = AuthStatus.loggedOut;
    _intranetLoggedIn = false;
    _externalLoggedIn = false;
    _sessionExpired = false;
    _username = null;
    _message = '已退出登录';
    _notify();
  }

  Future<void> _completeSuccess(
    String username,
    String password,
    bool remember,
    bool intranet,
  ) async {
    await CookieService.flush();
    await _session?.dispose();
    _session = null;
    _captcha = null;
    _status = AuthStatus.loggedIn;
    _intranetLoggedIn = intranet;
    _externalLoggedIn = !intranet;
    _sessionExpired = false;
    _username = username;
    _message = null;
    if (remember) await CredentialStore.save(username, password);
    await _persistUsername(username);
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
    _session?.dispose();
    super.dispose();
  }
}
