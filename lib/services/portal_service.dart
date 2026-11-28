import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'headless_web.dart';

enum PortalLoginOutcome { success, needCaptcha, needManual, failed }

class PortalLoginResult {
  const PortalLoginResult(this.outcome, {this.message});

  final PortalLoginOutcome outcome;
  final String? message;
}

class PortalPageState {
  const PortalPageState({
    required this.url,
    required this.host,
    required this.title,
    required this.hasPassword,
    required this.hasCaptcha,
  });

  final String url;
  final String host;
  final String title;
  final bool hasPassword;
  final bool hasCaptcha;

  /// 是否停留在统一身份认证页。
  bool get isLoginPage =>
      hasPassword || host.contains('authserver') || host.contains('cas.');

  factory PortalPageState.fromJson(Map<String, dynamic> json) {
    return PortalPageState(
      url: (json['url'] ?? '').toString(),
      host: (json['host'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      hasPassword: json['hasPassword'] == true,
      hasCaptcha: json['hasCaptcha'] == true,
    );
  }
}

/// 信息门户 / 统一身份认证的自动化封装。
///
/// 登录方式：把门户加载到一个不可见的 WebView 里，找到真实的登录表单，
/// 由 App 的原生输入框把账号密码填进页面并提交——密码仍然走学校页面自身的
/// 加密逻辑，App 不保存密码，也不需要逆向 CAS 的加密算法。
class PortalService {
  PortalService._();

  static final PortalService instance = PortalService._();

  static const String portalUrl = 'https://ehallsdp.njit.edu.cn';
  static const String intranetPortalUrl = 'http://ehall.njit.edu.cn';

  static const String _stateJs = r"""
(function () {
  function visible(el) {
    try {
      var r = el.getBoundingClientRect();
      var s = window.getComputedStyle(el);
      return r.width > 2 && r.height > 2 && s.visibility !== 'hidden' &&
        s.display !== 'none' && s.opacity !== '0';
    } catch (e) { return false; }
  }
  var pwd = null;
  var pwds = document.querySelectorAll('input[type=password]');
  for (var i = 0; i < pwds.length; i++) {
    if (visible(pwds[i])) { pwd = pwds[i]; break; }
  }
  var cap = false;
  var inputs = document.querySelectorAll('input');
  for (var j = 0; j < inputs.length; j++) {
    var it = inputs[j];
    var key = ((it.name || '') + (it.id || '') + (it.placeholder || '')).toLowerCase();
    if (/captcha|verify|checkcode|vcode|验证码/.test(key) && visible(it)) { cap = true; }
  }
  var imgs = document.querySelectorAll('img');
  for (var k = 0; k < imgs.length; k++) {
    var src = (imgs[k].src || '').toLowerCase();
    if (/captcha|validate|verify|checkcode/.test(src) && visible(imgs[k])) { cap = true; }
  }
  return JSON.stringify({
    url: location.href,
    host: location.host,
    title: document.title || '',
    hasPassword: !!pwd,
    hasCaptcha: cap
  });
})()
""";

  static const String _fillJs = r"""
(function (u, p) {
  function visible(el) {
    try {
      var r = el.getBoundingClientRect();
      var s = window.getComputedStyle(el);
      return r.width > 2 && r.height > 2 && s.visibility !== 'hidden' && s.display !== 'none';
    } catch (e) { return false; }
  }
  function setVal(el, v) {
    try {
      var proto = Object.getPrototypeOf(el);
      var desc = Object.getOwnPropertyDescriptor(proto, 'value');
      if (desc && desc.set) { desc.set.call(el, v); } else { el.value = v; }
    } catch (e) { el.value = v; }
    ['input', 'change', 'blur'].forEach(function (name) {
      try { el.dispatchEvent(new Event(name, { bubbles: true })); } catch (e) {}
    });
  }
  var all = document.querySelectorAll('input');
  var user = null, pwd = null, fallback = null;
  for (var i = 0; i < all.length; i++) {
    var el = all[i];
    if (!visible(el)) continue;
    var type = (el.type || 'text').toLowerCase();
    if (type === 'password') { pwd = el; continue; }
    if (type === 'checkbox' || type === 'hidden' || type === 'submit' ||
        type === 'button' || type === 'image' || type === 'file') continue;
    var key = ((el.id || '') + ' ' + (el.name || '') + ' ' + (el.placeholder || '') +
      ' ' + (el.autocomplete || '') + ' ' + (el.getAttribute('aria-label') || '')).toLowerCase();
    if (/user|account|uname|学号|账号|工号|name/.test(key)) user = el;
    if (!fallback) fallback = el;
  }
  if (!user) user = fallback;
  if (!user || !pwd) return 'NO_FORM';
  setVal(user, u);
  setVal(pwd, p);
  var candidates = document.querySelectorAll('button, input[type=submit], input[type=button], a, div[role=button]');
  var btn = null;
  for (var j = 0; j < candidates.length; j++) {
    var b = candidates[j];
    if (!visible(b)) continue;
    var text = ((b.innerText || b.value || '') + ' ' + (b.id || '') + ' ' + (b.className || '')).toLowerCase();
    if (/登录|login|submit|sign in|signin/.test(text)) { btn = b; break; }
  }
  if (btn) { btn.click(); return 'SUBMITTED_BTN'; }
  if (pwd.form) { pwd.form.submit(); return 'SUBMITTED_FORM'; }
  return 'NO_BUTTON';
})(__ARGS__)
""";

  static const String _appLinkJs = r"""
(function (k) {
  var out = [];
  var nodes = document.querySelectorAll('a[href]');
  for (var i = 0; i < nodes.length; i++) {
    var a = nodes[i];
    var t = ((a.innerText || a.textContent || '') + ' ' + (a.title || '')).replace(/\s+/g, ' ').trim();
    var h = a.href || '';
    if (!h) continue;
    if (t.indexOf(k) >= 0 || h.toLowerCase().indexOf('jwglxt') >= 0) {
      out.push({ t: t.slice(0, 60), h: h });
    }
  }
  return JSON.stringify(out);
})(__KEY__)
""";

  static const String _clickAppJs = r"""
(function (k) {
  var nodes = document.querySelectorAll('a, div, span, li, button');
  for (var i = 0; i < nodes.length; i++) {
    var n = nodes[i];
    var t = ((n.innerText || n.textContent || '')).replace(/\s+/g, ' ').trim();
    if (t.length === 0 || t.length > 16) continue;
    if (t.indexOf(k) < 0) continue;
    try { n.click(); return 'CLICKED'; } catch (e) {}
  }
  return 'NOT_FOUND';
})(__KEY__)
""";

  Future<PortalPageState?> probe() async {
    return runHeadlessPage<PortalPageState>(
      url: portalUrl,
      timeout: const Duration(seconds: 30),
      action: (InAppWebViewController controller) async {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        return _readState(controller);
      },
    );
  }

  Future<bool> isLoggedIn() async {
    final PortalPageState? state = await probe();
    if (state == null) return false;
    return !state.isLoginPage;
  }

  Future<PortalLoginResult> login(String username, String password) async {
    final PortalLoginResult? result = await runHeadlessPage<PortalLoginResult>(
      url: portalUrl,
      timeout: const Duration(seconds: 60),
      action: (InAppWebViewController controller) async {
        final PortalPageState? initial = await _readState(controller);
        if (initial == null) {
          return const PortalLoginResult(
            PortalLoginOutcome.failed,
            message: '无法读取登录页面',
          );
        }
        if (!initial.isLoginPage) {
          return const PortalLoginResult(PortalLoginOutcome.success);
        }
        if (initial.hasCaptcha) {
          return const PortalLoginResult(
            PortalLoginOutcome.needCaptcha,
            message: '该账号需要输入验证码',
          );
        }

        final String fillJs = _fillJs.replaceFirst(
          '__ARGS__',
          '${jsonEncode(username)}, ${jsonEncode(password)}',
        );
        final String? submitted = await _evalString(controller, fillJs);
        if (submitted != 'SUBMITTED_BTN' && submitted != 'SUBMITTED_FORM') {
          return PortalLoginResult(
            PortalLoginOutcome.needManual,
            message: '没有找到登录表单（$submitted）',
          );
        }

        for (int i = 0; i < 24; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 800));
          final PortalPageState? state = await _readState(controller);
          if (state == null) continue;
          if (!state.isLoginPage) {
            return const PortalLoginResult(PortalLoginOutcome.success);
          }
          if (state.hasCaptcha && i >= 2) {
            return const PortalLoginResult(
              PortalLoginOutcome.needCaptcha,
              message: '学校要求输入验证码',
            );
          }
        }
        return const PortalLoginResult(
          PortalLoginOutcome.needManual,
          message: '登录没有完成，请在应用内网页登录',
        );
      },
    );

    return result ??
        const PortalLoginResult(
          PortalLoginOutcome.failed,
          message: '无法访问信息门户，请检查网络',
        );
  }

  /// 在门户首页里找到某个应用（如「教务系统」）的真实地址。
  /// 校外访问时这个地址是 WebVPN 生成的，无法写死，只能从门户页面里取。
  Future<String?> resolveAppUrl(String keyword) async {
    return runHeadlessPage<String>(
      url: portalUrl,
      timeout: const Duration(seconds: 45),
      action: (InAppWebViewController controller) async {
        for (int attempt = 0; attempt < 3; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 1200));
          final String? linksJson = await _evalString(
            controller,
            _appLinkJs.replaceFirst('__KEY__', jsonEncode(keyword)),
          );
          final String? direct = _pickUrl(linksJson);
          if (direct != null) return direct;

          final String clickJs =
              _clickAppJs.replaceFirst('__KEY__', jsonEncode(keyword));
          final String? clicked = await _evalString(controller, clickJs);
          if (clicked == 'CLICKED') {
            for (int i = 0; i < 15; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 700));
              final WebUri? current = await controller.getUrl();
              final String url = current?.toString() ?? '';
              if (url.isNotEmpty && !_isPortalHome(url)) return url;
            }
          }
        }
        return null;
      },
    );
  }

  String? _pickUrl(String? linksJson) {
    if (linksJson == null || linksJson.isEmpty) return null;
    try {
      final dynamic decoded = jsonDecode(linksJson);
      if (decoded is! List) return null;
      String? fallback;
      for (final dynamic item in decoded) {
        if (item is Map) {
          final String href = (item['h'] ?? '').toString();
          if (!href.startsWith('http') || _isPortalHome(href)) continue;
          final String lower = href.toLowerCase();
          if (lower.contains('jwglxt') ||
              lower.contains('webvpn') ||
              lower.contains('casb')) {
            return href;
          }
          fallback ??= href;
        }
      }
      return fallback;
    } catch (_) {
      // ignore
    }
    return null;
  }

  bool _isPortalHome(String url) {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null) return true;
    final String host = uri.host.toLowerCase();
    if (!host.endsWith('njit.edu.cn')) return true;
    if (host.contains('authserver') || host.contains('cas')) return true;
    return uri.path.isEmpty ||
        uri.path == '/' ||
        uri.path == '/index' ||
        uri.path.startsWith('/index');
  }

  Future<PortalPageState?> _readState(InAppWebViewController controller) async {
    final String? raw = await _evalString(controller, _stateJs);
    if (raw == null || raw.isEmpty || raw == 'null') return null;
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return PortalPageState.fromJson(decoded);
      }
      if (decoded is Map) {
        return PortalPageState.fromJson(decoded.cast<String, dynamic>());
      }
    } catch (_) {
      // ignore
    }
    return null;
  }

  Future<String?> _evalString(
    InAppWebViewController controller,
    String source,
  ) async {
    try {
      final dynamic result = await controller.evaluateJavascript(source: source);
      if (result == null) return null;
      if (result is String) return result;
      return jsonEncode(result);
    } catch (_) {
      return null;
    }
  }
}
