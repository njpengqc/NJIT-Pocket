import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'cookie_service.dart';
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

/// 信息门户的探测与地址解析。
class PortalService {
  PortalService._();

  static final PortalService instance = PortalService._();

  static const String portalUrl = 'https://ehallsdp.njit.edu.cn';
  static const String intranetPortalUrl = 'http://ehall.njit.edu.cn';

  /// 信息门户里的应用 ID（来自门户「可用应用」列表）。
  static const String jwglAppId = '5904538791462728';
  static const String calendarAppId = '5632605728831874';

  static String appShowUrl(String appId) => '$portalUrl/appShow?appId=$appId';

  static String appShowUrlFor(bool intranet, String appId) =>
      '${portalUrlFor(intranet)}/appShow?appId=$appId';

  static String portalUrlFor(bool intranet) =>
      intranet ? intranetPortalUrl : portalUrl;

  static const String stateJs = r"""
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

  /// 把账号、密码、验证码填进学校登录页并提交（密码由页面自身加密）。
  static const String fillJs = r"""
(function (u, p, c) {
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
  var user = null, pwd = null, cap = null, fallback = null;
  for (var i = 0; i < all.length; i++) {
    var el = all[i];
    if (!visible(el)) continue;
    var type = (el.type || 'text').toLowerCase();
    if (type === 'password') { pwd = el; continue; }
    if (type === 'checkbox' || type === 'hidden' || type === 'submit' ||
        type === 'button' || type === 'image' || type === 'file') continue;
    var key = ((el.id || '') + ' ' + (el.name || '') + ' ' + (el.placeholder || '') +
      ' ' + (el.autocomplete || '') + ' ' + (el.getAttribute('aria-label') || '')).toLowerCase();
    if (/captcha|verify|checkcode|vcode|验证码/.test(key)) { cap = el; continue; }
    if (/user|account|uname|学号|账号|工号|name/.test(key)) user = el;
    if (!fallback) fallback = el;
  }
  if (!user) user = fallback;
  if (!user || !pwd) return 'NO_FORM';
  setVal(user, u);
  setVal(pwd, p);
  if (cap && c) setVal(cap, c);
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

  /// 把验证码图片转成 dataURL，避免处理 Cookie 和跨域。
  static const String captchaJs = r"""
(function () {
  var imgs = document.images;
  function keyOf(img) {
    return ((img.id || '') + ' ' + (img.name || '') + ' ' + (img.className || '') +
      ' ' + (img.src || '')).toLowerCase();
  }
  for (var i = 0; i < imgs.length; i++) {
    var img = imgs[i];
    if (!/captcha|validate|verify|checkcode|vcode/.test(keyOf(img))) continue;
    try {
      if (!img.complete || !img.naturalWidth) continue;
      var c = document.createElement('canvas');
      c.width = img.naturalWidth;
      c.height = img.naturalHeight;
      c.getContext('2d').drawImage(img, 0, 0);
      return c.toDataURL('image/png');
    } catch (e) { return ''; }
  }
  return '';
})()
""";

  static const String refreshCaptchaJs = r"""
(function () {
  var links = document.querySelectorAll('a, span, button, div');
  for (var i = 0; i < links.length; i++) {
    var t = (links[i].innerText || '').trim();
    if (t.length <= 8 && /换一张|刷新|看不清|点击刷新/.test(t)) {
      try { links[i].click(); return 'CLICKED'; } catch (e) {}
    }
  }
  var imgs = document.images;
  for (var j = 0; j < imgs.length; j++) {
    var img = imgs[j];
    var key = ((img.id || '') + ' ' + (img.className || '') + ' ' + (img.src || '')).toLowerCase();
    if (/captcha|validate|verify|checkcode|vcode/.test(key)) {
      try {
        var src = img.getAttribute('src') || img.src;
        var base = src.split('?')[0];
        img.setAttribute('src', base + '?t=' + Date.now());
        return 'REFRESHED';
      } catch (e) {}
    }
  }
  return 'NOT_FOUND';
})()
""";

  static const String appLinkJs = r"""
(function (k) {
  var out = [];
  var seen = {};
  function add(t, h) {
    if (!h || seen[h]) return;
    seen[h] = 1;
    out.push({ t: (t || '').slice(0, 60), h: h });
  }
  var nodes = document.querySelectorAll('a[href]');
  for (var i = 0; i < nodes.length; i++) {
    var a = nodes[i];
    var t = ((a.innerText || a.textContent || '') + ' ' + (a.title || '')).replace(/\s+/g, ' ').trim();
    var h = a.href || '';
    if (t.indexOf(k) >= 0 || h.toLowerCase().indexOf('jwglxt') >= 0) add(t, h);
  }
  var attrNodes = document.querySelectorAll('[amp-appid], [amp-url], [appid], [data-appid], [data-app-id], [appshowurl], [data-url]');
  for (var j = 0; j < attrNodes.length; j++) {
    var n = attrNodes[j];
    var text = ((n.innerText || n.textContent || '') + ' ' + (n.title || '') + ' ' + (n.getAttribute('amp-title') || '')).replace(/\s+/g, ' ').trim();
    if (text.length > 160) continue;
    if (text.indexOf(k) < 0) continue;
    var appId = n.getAttribute('amp-appid') || n.getAttribute('appid') || n.getAttribute('data-appid') || n.getAttribute('data-app-id');
    var raw = n.getAttribute('amp-url') || n.getAttribute('appshowurl') || n.getAttribute('data-url') || '';
    if (appId) add(text, location.origin + '/appShow?appId=' + encodeURIComponent(appId));
    else if (raw) add(text, raw.indexOf('http') === 0 ? raw : location.origin + '/' + raw.replace(/^\//, ''));
  }
  return JSON.stringify(out);
})(__KEY__)
""";

  static const String clickAppJs = r"""
(function (k) {
  var nodes = document.querySelectorAll('a, div, span, li, button');
  for (var i = 0; i < nodes.length; i++) {
    var n = nodes[i];
    var t = ((n.innerText || n.textContent || '')).replace(/\s+/g, ' ').trim();
    if (t.length === 0 || t.length > 16) continue;
    if (t.indexOf(k) < 0) continue;
    try {
      var ev = new MouseEvent('click', { bubbles: true, cancelable: true, view: window });
      n.dispatchEvent(ev);
      return 'CLICKED';
    } catch (e) {}
  }
  return 'NOT_FOUND';
})(__KEY__)
""";

  static const String framesJs = r"""
(function () {
  var out = [];
  var frames = document.querySelectorAll('iframe');
  for (var i = 0; i < frames.length; i++) {
    var src = frames[i].src || '';
    if (src.indexOf('http') === 0 && out.indexOf(src) < 0) out.push(src);
  }
  return JSON.stringify(out);
})()
""";

  Future<PortalPageState?> probe({bool intranet = false}) async {
    return runHeadlessPage<PortalPageState>(
      url: portalUrlFor(intranet),
      timeout: const Duration(seconds: 30),
      action: (InAppWebViewController controller) async {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        return readState(controller);
      },
    );
  }

  Future<bool> isLoggedIn({bool intranet = false}) async {
    final PortalPageState? state = await probe(intranet: intranet);
    if (state != null && !state.isLoginPage) return true;
    // 校外通过 WebVPN 进入教务后，登录态可能只落在教务域名上，
    // 此时门户探测会误判为未登录。
    return _hasJwglSession();
  }

  Future<bool> _hasJwglSession() async {
    for (final String url in <String>[
      'https://jwjxnew.njit.edu.cn/jwglxt/',
      'http://jwjxnew.njit.edu.cn/jwglxt/',
    ]) {
      try {
        final List<Cookie> cookies = await CookieManager.instance().getCookies(
          url: WebUri(url),
        );
        for (final Cookie cookie in cookies) {
          if ((cookie.name == 'JSESSIONID' || cookie.name == 'route') &&
              (cookie.value ?? '').isNotEmpty) {
            return true;
          }
        }
      } catch (_) {
        // ignore
      }
    }
    return false;
  }

  /// 在门户首页里找到某个应用（如「教务系统」）的真实地址。
  /// 校外访问时这个地址是 WebVPN 生成的，无法写死，只能从门户页面里取。
  Future<String?> resolveAppUrl(String keyword) async {
    // 已知门户应用直接走 appShow，省去逐页扫描，速度更快也更稳定。
    if (keyword.contains('教务')) return appShowUrl(jwglAppId);

    return runHeadlessPage<String>(
      url: portalUrl,
      timeout: const Duration(seconds: 50),
      action: (InAppWebViewController controller) async {
        for (int attempt = 0; attempt < 4; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 1800));
          await controller.evaluateJavascript(
            source: 'window.scrollTo(0, document.body.scrollHeight);',
          );
          final String? linksJson = await evalString(
            controller,
            appLinkJs.replaceFirst('__KEY__', jsonEncode(keyword)),
          );
          final String? direct = pickUrl(linksJson);
          if (direct != null) return direct;

          final String clickJs =
              clickAppJs.replaceFirst('__KEY__', jsonEncode(keyword));
          final String? clicked = await evalString(controller, clickJs);
          if (clicked == 'CLICKED') {
            final String? url = await _waitForNavigation(controller);
            if (url != null) return url;
          }

          // 有些门户把应用中心放在 iframe 里，跨域无法直接读取，只能逐个进入。
          if (attempt <= 1) {
            final String? framesJson =
                await evalString(controller, framesJs);
            final List<String> frames = _decodeFrames(framesJson);
            for (final String frame in frames.take(4)) {
              if (!frame.startsWith('http')) continue;
              try {
                await controller.loadUrl(
                  urlRequest: URLRequest(url: WebUri(frame)),
                );
              } catch (_) {
                continue;
              }
              await Future<void>.delayed(const Duration(milliseconds: 1600));
              final String? frameLinks = await evalString(
                controller,
                appLinkJs.replaceFirst('__KEY__', jsonEncode(keyword)),
              );
              final String? frameDirect = pickUrl(frameLinks);
              if (frameDirect != null) return frameDirect;

              final String? frameClicked =
                  await evalString(controller, clickJs);
              if (frameClicked == 'CLICKED') {
                final String? url = await _waitForNavigation(controller);
                if (url != null) return url;
              }
            }
          }
        }
        return null;
      },
    );
  }

  static const String clickTextJs = r'''
(function(text, exact){
  function visible(el){
    try{
      var r = el.getBoundingClientRect();
      var s = window.getComputedStyle(el);
      return r.width > 2 && r.height > 2 && s.display !== 'none' &&
        s.visibility !== 'hidden' && s.opacity !== '0';
    }catch(e){ return false; }
  }
  var docs = [document];
  for (var f = 0; f < window.frames.length; f++) {
    try { docs.push(window.frames[f].document); } catch (e) {}
  }
  for (var d = 0; d < docs.length; d++) {
    var doc = docs[d];
    if (!doc) continue;
    var nodes = doc.querySelectorAll('a,button,li,div,span,h5,p');
    for (var i = 0; i < nodes.length; i++) {
      var node = nodes[i];
      var value = (node.innerText || node.textContent || '').replace(/\s+/g, '');
      if (!value || value.length > 12) continue;
      var matched = exact ? value === text : value.indexOf(text) >= 0;
      if (!matched || !visible(node)) continue;
      try {
        if (typeof node.click === 'function') {
          node.click();
        } else {
          ['mousedown','mouseup','click'].forEach(function(name){
            node.dispatchEvent(new MouseEvent(name, {
              bubbles: true, cancelable: true, view: window
            }));
          });
        }
        return 'OK';
      } catch (e) {}
    }
  }
  return 'NO';
})(__TEXT__, __EXACT__)
''';

  static const String serviceFramesJs = r'''
(function(){
  var out = [];
  function add(url){
    if (url && out.indexOf(url) < 0) out.push(url);
  }
  var docs = [document];
  for (var f = 0; f < window.frames.length; f++) {
    try {
      add(window.frames[f].location.href);
      docs.push(window.frames[f].document);
    } catch (e) {}
  }
  for (var d = 0; d < docs.length; d++) {
    if (!docs[d]) continue;
    var frames = docs[d].querySelectorAll('iframe');
    for (var i = 0; i < frames.length; i++) {
      if (frames[i].src) add(frames[i].src);
    }
  }
  return JSON.stringify(out);
})()
''';

  /// 从门户进入某个应用，返回业务系统（教务 / WebVPN）的真实地址。
  ///
  /// 不能只靠固定的 appId：学校门户里的应用名可能是「教务系统新」，
  /// appId 也会随门户升级变化。这里按「可用应用 → 教务服务 → 教务系统」
  /// 的顺序模拟人工点击，并扫描同源 iframe 里的业务地址。
  Future<String?> launchApp(
    String appId, {
    bool intranet = false,
  }) async {
    // 优先走门户接口：appBizInfo 直接返回教务的真实入口，
    // 再由 WebVPN 的 fetch 钩子改写成校外可访问地址。
    final String? apiUrl = await _resolveAppViaApi(appId, intranet);
    if (apiUrl != null && apiUrl.isNotEmpty) {
      if (_isServiceUrl(apiUrl)) return apiUrl;
      final String? followed = await _followToService(apiUrl);
      if (followed != null) return followed;
    }

    final Completer<String> captured = Completer<String>();
    InAppWebViewController? controller;

    final HeadlessInAppWebView headless = HeadlessInAppWebView(
      // 用桌面尺寸打开门户，否则会进入移动版，找不到「可用应用」。
      initialSize: const Size(1280, 900),
      initialUrlRequest: URLRequest(
        url: WebUri(portalUrlFor(intranet)),
      ),
      initialSettings: headlessWebSettings(multipleWindows: true),
      onWebViewCreated: (InAppWebViewController webController) {
        controller = webController;
      },
      onCreateWindow: (
        InAppWebViewController webController,
        CreateWindowAction action,
      ) async {
        final String url = action.request.url?.toString() ?? '';
        if (_isServiceUrl(url) && !captured.isCompleted) captured.complete(url);
        return false;
      },
      onLoadStop: (InAppWebViewController webController, WebUri? url) {
        final String current = url?.toString() ?? '';
        if (_isServiceUrl(current) && !captured.isCompleted) {
          captured.complete(current);
        }
      },
    );

    try {
      await headless.run();
      await Future<void>.delayed(const Duration(milliseconds: 2600));
      if (controller == null) return null;

      for (int i = 0; i < 38; i++) {
        if (captured.isCompleted) break;

        final String current =
            (await controller!.getUrl())?.toString() ?? '';
        if (_isServiceUrl(current)) {
          captured.complete(current);
          break;
        }

        // 先按门户首页的应用卡片尝试。
        if (i < 6) {
          await _clickAppId(controller!, appId);
        }
        // 首页没有卡片时，打开左侧「可用应用」。
        if (i == 4) {
          await _clickText(controller!, '可用应用', true);
        }
        if (i >= 5 && i <= 14) {
          await _clickText(controller!, '教务服务', false);
          await _clickText(controller!, '教务系统', false);
        }
        if (i >= 3) {
          await _clickText(controller!, '进入服务', false);
          await _clickText(controller!, '进入系统', false);
        }

        final String? frameUrl = await _serviceFrameUrl(controller!);
        if (frameUrl != null) {
          captured.complete(frameUrl);
          break;
        }

        await Future<void>.delayed(const Duration(milliseconds: 800));
      }

      if (!captured.isCompleted) return null;
      final String result = await captured.future;
      return result.contains('404.html') ? null : result;
    } catch (_) {
      return null;
    } finally {
      try {
        await headless.dispose();
      } catch (_) {
        // ignore
      }
    }
  }

  /// 通过门户接口拿到应用入口。WebVPN 会改写页面内的 fetch 地址，
  /// 因此在校外也能请求内网应用入口，并拿到改写后的响应地址。
  static Future<String?> _resolveAppViaApi(
    String appId,
    bool intranet,
  ) async {
    return runHeadlessPage<String>(
      url: portalUrlFor(intranet),
      timeout: const Duration(seconds: 45),
      action: (InAppWebViewController controller) async {
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        await controller.evaluateJavascript(
          source: _appApiJs(appId),
        );
        for (int i = 0; i < 32; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          final dynamic raw = await controller.evaluateJavascript(
            source: 'JSON.stringify(window.__njitApp || null)',
          );
          if (raw is! String || raw.isEmpty || raw == 'null') continue;
          try {
            final dynamic decoded = jsonDecode(raw);
            if (decoded is Map && decoded['done'] == true) {
              final String url = (decoded['url'] ?? '').toString();
              return url.isEmpty ? null : url;
            }
          } catch (_) {
            // ignore
          }
        }
        return null;
      },
    );
  }

  static String _appApiJs(String appId) => '''
(async function(){
  window.__njitApp = {done:false, url:'', error:''};
  try {
    var base = location.href.split('/new/index.html')[0];
    if (base.indexOf('/http/') < 0) base = location.origin;
    var infoUrl = base + '/jsonp/appBizInfo.json?appId=' +
      encodeURIComponent(${jsonEncode(appId)});
    var info = await fetch(infoUrl, {credentials:'include'})
      .then(function(r){ return r.json(); });
    var app = info.result || {};
    var target = app.pcOpenUrl ||
      (app.appPc && app.appPc.entranceUrl) ||
      app.entranceUrl || '';
    if (!target) {
      window.__njitApp = {done:true, url:'', error:'NO_TARGET'};
      return;
    }
    var response = await fetch(target, {
      credentials: 'include',
      redirect: 'follow'
    });
    var rewritten = '';
    try {
      var link = document.createElement('a');
      link.href = target;
      document.body.appendChild(link);
      rewritten = link.href;
      document.body.removeChild(link);
    } catch (e) {}
    // WebVPN 会改写请求地址，performance 里记录的是真正访问的 URL。
    var entries = performance.getEntriesByType('resource');
    for (var i = entries.length - 1; i >= 0; i--) {
      var name = entries[i].name || '';
      if (name.indexOf('jziotlogin') >= 0 || name.indexOf('/jwglxt') >= 0) {
        rewritten = name;
        break;
      }
    }
    window.__njitApp = {
      done:true,
      url: rewritten || response.url,
      responseUrl: response.url,
      error:''
    };
  } catch (e) {
    window.__njitApp = {done:true, url:'', error:String(e)};
  }
})();
''';

  /// 打开应用入口并等待跳到 /jwglxt 页面。
  static Future<String?> _followToService(String url) async {
    return runHeadlessPage<String>(
      url: url,
      timeout: const Duration(seconds: 45),
      action: (InAppWebViewController controller) async {
        for (int i = 0; i < 30; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          final String current =
              (await controller.getUrl())?.toString() ?? '';
          if (_isServiceUrl(current)) return current;
        }
        return null;
      },
    );
  }

  static Future<void> _clickText(
    InAppWebViewController controller,
    String text,
    bool exact,
  ) async {    final String js = clickTextJs
        .replaceFirst('__TEXT__', jsonEncode(text))
        .replaceFirst('__EXACT__', exact ? 'true' : 'false');
    await evalString(controller, js);
  }

  static Future<void> _clickAppId(
    InAppWebViewController controller,
    String appId,
  ) async {
    final String js =
        "(function(id){var el=document.querySelector('[amp-appid=\"'+id+'\"]');"
        "if(!el)return 'NO';var t=el.querySelector('h5')||el;"
        "['mousedown','mouseup','click'].forEach(function(k){"
        "t.dispatchEvent(new MouseEvent(k,{bubbles:true,cancelable:true,view:window}));"
        "el.dispatchEvent(new MouseEvent(k,{bubbles:true,cancelable:true,view:window}));});"
        "return 'OK';})(${jsonEncode(appId)})";
    await evalString(controller, js);
  }

  static Future<String?> _serviceFrameUrl(
    InAppWebViewController controller,
  ) async {
    final String? raw = await evalString(controller, serviceFramesJs);
    if (raw == null || raw.isEmpty) return null;
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final dynamic item in decoded) {
          final String url = item.toString();
          if (_isServiceUrl(url)) return url;
        }
      }
    } catch (_) {
      // ignore
    }
    return null;
  }

  static bool _isServiceUrl(String url) {
    if (url.isEmpty || url.endsWith('404.html')) return false;
    // 只认真正进入教务系统的地址。CAS / WebVPN 的登录页也带 casb.njit.edu.cn，
    // 以前会把登录页误当成业务地址缓存下来，导致后续一直读不到教务数据。
    return url.toLowerCase().contains('/jwglxt');
  }

  static Future<String?> _waitForNavigation(
    InAppWebViewController controller,
  ) async {
    for (int i = 0; i < 18; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final WebUri? current = await controller.getUrl();
      final String url = current?.toString() ?? '';
      if (url.isNotEmpty && !isPortalHome(url)) return url;
    }
    return null;
  }

  static List<String> _decodeFrames(String? raw) {
    if (raw == null || raw.isEmpty) return <String>[];
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((dynamic item) => item.toString()).toList();
      }
    } catch (_) {
      // ignore
    }
    return <String>[];
  }

  static String? pickUrl(String? linksJson) {
    if (linksJson == null || linksJson.isEmpty) return null;
    try {
      final dynamic decoded = jsonDecode(linksJson);
      if (decoded is! List) return null;
      String? fallback;
      for (final dynamic item in decoded) {
        if (item is Map) {
          final String href = (item['h'] ?? '').toString();
          if (!href.startsWith('http') || isPortalHome(href)) continue;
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

  static bool isPortalHome(String url) {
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

  static Future<PortalPageState?> readState(
    InAppWebViewController controller,
  ) async {
    final String? raw = await evalString(controller, stateJs);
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

  static Future<String?> evalString(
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

/// 一次挂在后台的登录会话：保留页面状态，才能显示并刷新验证码。
class PortalLoginSession {
  HeadlessInAppWebView? _headless;
  InAppWebViewController? _controller;

  bool get isReady => _controller != null;

  Future<bool> start({String url = PortalService.portalUrl}) async {
    await dispose();

    final Completer<void> loaded = Completer<void>();
    final HeadlessInAppWebView headless = HeadlessInAppWebView(
      initialSize: const Size(390, 844),
      initialUrlRequest: URLRequest(url: WebUri(url)),
      initialSettings: headlessWebSettings(),
      onWebViewCreated: (InAppWebViewController controller) {
        _controller = controller;
      },
      onLoadStop: (InAppWebViewController controller, WebUri? currentUrl) {
        if (!loaded.isCompleted) loaded.complete();
      },
      onReceivedError: (
        InAppWebViewController controller,
        WebResourceRequest request,
        WebResourceError error,
      ) {
        if (request.isForMainFrame == true && !loaded.isCompleted) {
          loaded.complete();
        }
      },
    );
    _headless = headless;

    try {
      await headless.run();
      await loaded.future.timeout(const Duration(seconds: 40));
      await Future<void>.delayed(const Duration(milliseconds: 900));
      return _controller != null;
    } catch (_) {
      return false;
    }
  }

  Future<PortalPageState?> readState() async {
    final InAppWebViewController? controller = _controller;
    if (controller == null) return null;
    return PortalService.readState(controller);
  }

  Future<Uint8List?> captchaBytes() async {
    final InAppWebViewController? controller = _controller;
    if (controller == null) return null;
    final String? raw = await PortalService.evalString(
      controller,
      PortalService.captchaJs,
    );
    if (raw == null || !raw.startsWith('data:image')) return null;
    final int comma = raw.indexOf(',');
    if (comma < 0) return null;
    try {
      return base64Decode(raw.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> refreshCaptcha() async {
    final InAppWebViewController? controller = _controller;
    if (controller == null) return null;
    await PortalService.evalString(controller, PortalService.refreshCaptchaJs);
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    return captchaBytes();
  }

  Future<PortalLoginOutcome> submit({
    required String username,
    required String password,
    String? captcha,
  }) async {
    final InAppWebViewController? controller = _controller;
    if (controller == null) return PortalLoginOutcome.failed;

    final PortalPageState? state = await readState();
    if (state != null && !state.isLoginPage) {
      await CookieService.flush();
      return PortalLoginOutcome.success;
    }

    final String fillJs = PortalService.fillJs.replaceFirst(
      '__ARGS__',
      '${jsonEncode(username)}, ${jsonEncode(password)}, ${jsonEncode(captcha ?? '')}',
    );
    final String? submitted =
        await PortalService.evalString(controller, fillJs);
    if (submitted != 'SUBMITTED_BTN' && submitted != 'SUBMITTED_FORM') {
      return PortalLoginOutcome.needManual;
    }

    for (int i = 0; i < 25; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      final PortalPageState? current = await readState();
      if (current == null) continue;
      if (!current.isLoginPage) {
        await CookieService.flush();
        return PortalLoginOutcome.success;
      }
      if (current.hasCaptcha && i >= 2) {
        return PortalLoginOutcome.needCaptcha;
      }
    }
    return PortalLoginOutcome.needManual;
  }

  Future<void> dispose() async {
    final HeadlessInAppWebView? headless = _headless;
    _headless = null;
    _controller = null;
    if (headless == null) return;
    try {
      await headless.dispose();
    } catch (_) {
      // ignore
    }
  }
}
