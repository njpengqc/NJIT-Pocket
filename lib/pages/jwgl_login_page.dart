import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../services/cookie_service.dart';
import '../services/jwgl_service.dart';
import '../services/portal_service.dart';

/// 教务系统登录兜底：统一身份认证需要滑块 / 验证码时，让用户在学校页面完成一次。
class JwglLoginPage extends StatefulWidget {
  const JwglLoginPage({super.key, required this.onCampus});

  final bool onCampus;

  @override
  State<JwglLoginPage> createState() => _JwglLoginPageState();
}

class _JwglLoginPageState extends State<JwglLoginPage> {
  bool _loading = true;
  bool _finished = false;

  String get _initialUrl => widget.onCampus
      ? 'http://jwjxnew.njit.edu.cn/jwglxt/xtgl/login_slogin.html'
      : PortalService.portalUrlFor(false);

  Future<void> _onLoadStop(String url) async {
    if (_finished) return;
    final String lower = url.toLowerCase();
    if (!lower.contains('/jwglxt')) return;
    if (lower.contains('login_slogin') || lower.contains('authserver')) return;

    _finished = true;
    await JwglService.instance.cacheBaseFromUrl(
      url,
      onCampus: widget.onCampus,
    );
    await CookieService.flush();
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '登录教务系统',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () async {
              await CookieService.flush();
              if (!mounted) return;
              Navigator.of(context).pop(_finished);
            },
            child: const Text('完成'),
          ),
        ],
      ),
      body: Stack(
        children: <Widget>[
          InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri(_initialUrl)),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              domStorageEnabled: true,
              databaseEnabled: true,
              thirdPartyCookiesEnabled: true,
              cacheEnabled: true,
              useHybridComposition: true,
              useShouldOverrideUrlLoading: true,
              supportZoom: true,
              builtInZoomControls: true,
              displayZoomControls: false,
              mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
              transparentBackground: false,
            ),
            onLoadStop: (InAppWebViewController controller, WebUri? url) async {
              if (mounted) setState(() => _loading = false);
              await _onLoadStop(url?.toString() ?? '');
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
    );
  }
}
