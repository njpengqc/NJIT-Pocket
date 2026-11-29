import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../services/cookie_service.dart';
import '../services/jwgl_service.dart';

/// 教务系统入口：直接打开学校教务页面，由用户在页面内完成登录
/// （统一身份认证可能需要滑块 / 验证码），登录后同一 WebView 保存会话，
/// 课表、学籍、培养方案都复用这个会话。
class JwglLoginPage extends StatefulWidget {
  const JwglLoginPage({super.key, required this.onCampus});

  final bool onCampus;

  @override
  State<JwglLoginPage> createState() => _JwglLoginPageState();
}

class _JwglLoginPageState extends State<JwglLoginPage> {
  String _url = '';
  bool _loading = true;
  bool _loggedIn = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    final String url = await JwglService.instance.entryUrl(
      onCampus: widget.onCampus,
    );
    if (!mounted) return;
    setState(() => _url = url);
  }

  Future<void> _onLoadStop(String url) async {
    final String lower = url.toLowerCase();
    if (!lower.contains('/jwglxt')) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (lower.contains('login_slogin') || lower.contains('authserver')) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    await JwglService.instance.cacheBaseFromUrl(
      url,
      onCampus: widget.onCampus,
    );
    await CookieService.flush();
    if (!mounted) return;
    setState(() {
      _loggedIn = true;
      _loading = false;
    });
  }

  bool _autoOpening = false;

  /// 校外从门户进入时，自动点开「可用应用 → 教务服务 → 教务系统」。
  Future<void> _autoOpenJwgl(InAppWebViewController controller) async {
    if (widget.onCampus || _autoOpening) return;
    _autoOpening = true;
    try {
      for (int i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        if (!mounted) return;
        final String current =
            (await controller.getUrl())?.toString() ?? '';
        final String lower = current.toLowerCase();
        if (lower.contains('authserver') || lower.contains('login')) return;
        if (lower.contains('/jwglxt')) return;
        if (!lower.contains('casb.njit.edu.cn') &&
            !lower.contains('ehallsdp.njit.edu.cn')) {
          continue;
        }
        await _clickText(controller, '可用应用');
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await _clickText(controller, '教务服务');
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await _clickText(controller, '教务系统');
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await _clickText(controller, '进入服务');
      }
    } finally {
      _autoOpening = false;
    }
  }

  Future<void> _clickText(
    InAppWebViewController controller,
    String text,
  ) async {
    final String js = r'''
(function(text){
  function visible(el){
    try{
      var r = el.getBoundingClientRect();
      var s = window.getComputedStyle(el);
      return r.width > 2 && r.height > 2 && s.display !== 'none' &&
        s.visibility !== 'hidden';
    }catch(e){ return false; }
  }
  var docs = [document];
  for (var f = 0; f < window.frames.length; f++) {
    try { docs.push(window.frames[f].document); } catch (e) {}
  }
  for (var d = 0; d < docs.length; d++) {
    var nodes = docs[d].querySelectorAll('a,button,li,div,span,h5,p');
    for (var i = 0; i < nodes.length; i++) {
      var value = (nodes[i].innerText || nodes[i].textContent || '')
        .replace(/\s+/g, '');
      if (!value || value.length > 12) continue;
      if (value.indexOf(text) < 0 || !visible(nodes[i])) continue;
      try { nodes[i].click(); return 'OK'; } catch (e) {}
    }
  }
  return 'NO';
})(__TEXT__)
'''
        .replaceFirst('__TEXT__', jsonEncode(text));
    try {
      await controller.evaluateJavascript(source: js);
    } catch (_) {
      // ignore
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '教务系统',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () async {
              await CookieService.flush();
              if (!mounted) return;
              Navigator.of(context).pop(_loggedIn);
            },
            child: const Text('完成'),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_loggedIn)
            Container(
              width: double.infinity,
              color: const Color(0xFF16A34A).withOpacity(0.1),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: Color(0xFF16A34A),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '教务系统已登录，返回后可直接同步课表、学籍与培养方案',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: const Color(0xFF15803D),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _url.isEmpty
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : Stack(
                    children: <Widget>[
                      InAppWebView(
                        initialUrlRequest: URLRequest(url: WebUri(_url)),
                        initialSettings: InAppWebViewSettings(
                          javaScriptEnabled: true,
                          domStorageEnabled: true,
                          databaseEnabled: true,
                          thirdPartyCookiesEnabled: true,
                          cacheEnabled: true,
                          useHybridComposition: true,
                          useShouldOverrideUrlLoading: true,
                          supportMultipleWindows: true,
                          supportZoom: true,
                          builtInZoomControls: true,
                          displayZoomControls: false,
                          mixedContentMode:
                              MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
                          transparentBackground: false,
                        ),
                        onCreateWindow: (
                          InAppWebViewController controller,
                          CreateWindowAction action,
                        ) async {
                          final WebUri? target = action.request.url;
                          if (target != null) {
                            await controller.loadUrl(
                              urlRequest: URLRequest(url: target),
                            );
                          }
                          return false;
                        },
                        onLoadStop:
                            (InAppWebViewController controller, WebUri? url) async {
                          await _onLoadStop(url?.toString() ?? '');
                          await _autoOpenJwgl(controller);
                        },
                        onProgressChanged: (_, int progress) {
                          if (!mounted) return;
                          setState(() => _loading = progress < 100);
                        },
                      ),
                      if (_loading)
                        const Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
