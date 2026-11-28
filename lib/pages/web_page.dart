import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:provider/provider.dart';

import '../models/site.dart';
import '../services/cookie_service.dart';
import '../services/launcher_service.dart';
import '../state/network_controller.dart';

/// 内置浏览器：所有入口都在 App 内打开，登录态在同一个 Cookie 容器中共享。
class WebPage extends StatefulWidget {
  const WebPage({super.key, required this.site, this.overrideUrl});

  final Site site;
  final String? overrideUrl;

  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage> {
  InAppWebViewController? _controller;

  late String _url;
  String? _currentUrl;
  bool _loading = true;
  double _progress = 0;
  bool _canGoBack = false;
  bool _mainFrameError = false;

  @override
  void initState() {
    super.initState();
    final NetworkController network = context.read<NetworkController>();
    // 网络还在检测时按校园网处理（绝大多数使用场景），加载失败后仍可一键切换。
    final bool preferCampus = network.status == CampusNetwork.intranet ||
        network.status == CampusNetwork.checking;
    _url = widget.overrideUrl ?? widget.site.resolveUrl(onCampus: preferCampus);
    _currentUrl = _url;
  }

  // ---------------------------------------------------------------- 导航

  Future<void> _handleBack() async {
    final InAppWebViewController? controller = _controller;
    if (controller != null) {
      try {
        if (await controller.canGoBack()) {
          await controller.goBack();
          return;
        }
      } catch (_) {
        // 忽略 WebView 已销毁等异常，直接退出页面。
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _loadUrl(String url) async {
    setState(() {
      _url = url;
      _currentUrl = url;
      _mainFrameError = false;
      _loading = true;
      _progress = 0;
    });
    final InAppWebViewController? controller = _controller;
    if (controller == null) return;
    await controller.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
  }

  Future<void> _updateCanGoBack() async {
    final InAppWebViewController? controller = _controller;
    if (controller == null) return;
    try {
      final bool canGoBack = await controller.canGoBack();
      if (mounted && canGoBack != _canGoBack) {
        setState(() => _canGoBack = canGoBack);
      }
    } catch (_) {
      // ignore
    }
  }

  String? get _alternateUrl {
    final String? alternate = widget.site.alternateUrl(_url);
    if (alternate == null || alternate == _url) return null;
    return alternate;
  }

  String get _displayHost {
    final Uri? uri = Uri.tryParse(_currentUrl ?? _url);
    if (uri == null || uri.host.isEmpty) return widget.site.hostLabel;
    return uri.host;
  }

  String get _currentLink {
    final String? current = _currentUrl;
    if (current != null && current.isNotEmpty) return current;
    return _url;
  }

  // ---------------------------------------------------------------- 回调

  Future<NavigationActionPolicy> _handleNavigation(
    InAppWebViewController controller,
    NavigationAction action,
  ) async {
    final String raw = action.request.url?.toString() ?? '';
    if (raw.isEmpty) return NavigationActionPolicy.ALLOW;
    final Uri? uri = Uri.tryParse(raw);
    if (uri == null) return NavigationActionPolicy.ALLOW;

    const Set<String> webSchemes = <String>{
      'http',
      'https',
      'about',
      'data',
      'blob',
      'javascript',
    };
    if (webSchemes.contains(uri.scheme.toLowerCase())) {
      return NavigationActionPolicy.ALLOW;
    }

    // weixin://、alipays://、tel:、mailto:、intent:// 等交给系统处理。
    final bool opened = await LauncherService.openExternal(raw);
    if (!opened && mounted) {
      await LauncherService.copy(
        context,
        raw,
        message: '当前设备无法直接打开该链接，已复制，可在微信中粘贴访问',
      );
    }
    return NavigationActionPolicy.CANCEL;
  }

  Future<void> _handleDownload(DownloadStartRequest request) async {
    final String url = request.url.toString();
    final String filename = request.suggestedFilename ?? '未命名文件';
    final int? contentLength = request.contentLength;
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '下载文件',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  filename,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
                if (contentLength != null && contentLength > 0) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    '${(contentLength / 1024 / 1024).toStringAsFixed(1)} MB',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  '附件下载由系统浏览器完成；若下载后要求登录，请先回 App 内登录对应站点。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          LauncherService.copy(
                            context,
                            url,
                            message: '下载链接已复制',
                          );
                        },
                        child: const Text('复制链接'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          LauncherService.openExternal(url);
                        },
                        child: const Text('用系统下载'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------- 菜单

  Future<void> _onMenuSelected(String value) async {
    switch (value) {
      case 'reload':
        await _controller?.reload();
        break;
      case 'copy':
        if (mounted) {
          await LauncherService.copy(context, _currentLink, message: '链接已复制');
        }
        break;
      case 'browser':
        final bool opened = await LauncherService.openExternal(_currentLink);
        if (!opened && mounted) {
          await LauncherService.copy(context, _currentLink);
        }
        break;
      case 'switch':
        final String? alternate = _alternateUrl;
        if (alternate != null) await _loadUrl(alternate);
        break;
      case 'clear':
        await _confirmClearLoginData();
        break;
      case 'info':
        if (mounted) _showSiteInfo();
        break;
    }
  }

  Future<void> _confirmClearLoginData() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('清除登录数据？'),
        content: const Text(
          '将清空 App 内所有站点的 Cookie 与本地网页存储，所有系统都需要重新登录。此操作不可撤销。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await CookieService.clearLoginData();
    if (!mounted) return;
    await _controller?.reload();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已清除登录数据')),
    );
  }

  void _showSiteInfo() {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(widget.site.name),
        content: Text(widget.site.note ?? widget.site.summary),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _menuEntry(String value, IconData icon, String label) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20),
          const SizedBox(width: 12),
          Text(label, style: const TextStyle(fontSize: 14)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- 构建

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool showProgress = _loading;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          leading: IconButton(
            tooltip: '关闭',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                widget.site.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                _displayHost,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          bottom: showProgress
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(2),
                  child: LinearProgressIndicator(
                    value: _progress > 0 && _progress < 1 ? _progress : null,
                    minHeight: 2,
                    backgroundColor: theme.colorScheme.primary.withOpacity(0.08),
                  ),
                )
              : null,
          actions: <Widget>[
            if (_canGoBack)
              IconButton(
                tooltip: '返回上一页',
                onPressed: _handleBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
            PopupMenuButton<String>(
              tooltip: '更多',
              onSelected: _onMenuSelected,
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                _menuEntry('reload', Icons.refresh_rounded, '刷新'),
                _menuEntry('copy', Icons.link_rounded, '复制链接'),
                _menuEntry('browser', Icons.open_in_browser_rounded, '用浏览器打开'),
                if (_alternateUrl != null)
                  _menuEntry(
                    'switch',
                    Icons.swap_horiz_rounded,
                    _alternateUrl!.contains('ehall.njit.edu.cn')
                        ? '切换至校内地址'
                        : '切换至校外地址',
                  ),
                _menuEntry('info', Icons.info_outline_rounded, '关于本入口'),
                const PopupMenuDivider(),
                _menuEntry('clear', Icons.logout_rounded, '清除登录数据'),
              ],
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            if (widget.site.viaPortal) const _PortalBanner(),
            Expanded(
              child: Stack(
                children: <Widget>[
                  InAppWebView(
                    initialUrlRequest: URLRequest(url: WebUri(_url)),
                    initialSettings: _buildSettings(),
                    onWebViewCreated: (InAppWebViewController controller) {
                      _controller = controller;
                    },
                    onLoadStart: (InAppWebViewController controller, WebUri? url) {
                      if (!mounted) return;
                      setState(() {
                        _loading = true;
                        _mainFrameError = false;
                        if (url != null) _currentUrl = url.toString();
                      });
                    },
                    onLoadStop: (InAppWebViewController controller, WebUri? url) async {
                      if (!mounted) return;
                      setState(() {
                        _loading = false;
                        _progress = 1;
                        if (url != null) _currentUrl = url.toString();
                      });
                      await _maybeEnterPortalApp(controller, url);
                      await _updateCanGoBack();
                    },
                    onProgressChanged: (InAppWebViewController controller, int progress) {
                      if (!mounted) return;
                      setState(() {
                        _progress = progress / 100;
                        if (progress >= 100) _loading = false;
                      });
                    },
                    onReceivedError: (
                      InAppWebViewController controller,
                      WebResourceRequest request,
                      WebResourceError error,
                    ) {
                      if (request.isForMainFrame == true && mounted) {
                        setState(() {
                          _mainFrameError = true;
                          _loading = false;
                        });
                      }
                    },
                    shouldOverrideUrlLoading: _handleNavigation,
                    onDownloadStartRequest: (
                      InAppWebViewController controller,
                      DownloadStartRequest request,
                    ) async {
                      await _handleDownload(request);
                    },
                  ),
                  if (_loading && _progress < 0.1)
                    const Center(
                      child: SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      ),
                    ),
                  if (_mainFrameError)
                    _ErrorOverlay(
                      siteName: widget.site.name,
                      alternateUrl: _alternateUrl,
                      onRetry: () => _controller?.reload(),
                      onSwitch: () {
                        final String? alternate = _alternateUrl;
                        if (alternate != null) _loadUrl(alternate);
                      },
                      onOpenBrowser: () async {
                        await LauncherService.openExternal(_currentLink);
                      },
                      onCopy: () {
                        LauncherService.copy(context, _currentLink);
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 门户应用详情页（appShow）需要再点一次「进入服务」才会跳转到业务系统，
  /// 这里自动完成这一步，避免用户点进教务后停在详情页。
  Future<void> _maybeEnterPortalApp(
    InAppWebViewController controller,
    WebUri? url,
  ) async {
    final String current = url?.toString() ?? '';
    if (!current.contains('/appShow')) return;

    const String js =
        "(function(){var e=document.getElementById('ampDetailEnter');"
        "if(e&&e.offsetParent!==null){e.click();return 'CLICKED';}"
        "var n=document.querySelectorAll('div,button,a,span');"
        "for(var i=0;i<n.length;i++){var t=(n[i].innerText||'').trim();"
        "if(t==='进入服务'||t==='进入系统'){n[i].click();return 'CLICKED';}}"
        "return 'NO';})()";

    for (int i = 0; i < 4; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 900));
      try {
        final WebUri? now = await controller.getUrl();
        if (now == null || !now.toString().contains('/appShow')) return;
        final dynamic result = await controller.evaluateJavascript(source: js);
        if (result == 'CLICKED') return;
      } catch (_) {
        return;
      }
    }
  }

  InAppWebViewSettings _buildSettings() {
    if (Platform.isAndroid) {
      return InAppWebViewSettings(
        javaScriptEnabled: true,
        domStorageEnabled: true,
        databaseEnabled: true,
        javaScriptCanOpenWindowsAutomatically: true,
        supportMultipleWindows: false,
        mediaPlaybackRequiresUserGesture: false,
        useShouldOverrideUrlLoading: true,
        useOnDownloadStart: true,
        cacheEnabled: true,
        allowFileAccess: true,
        allowContentAccess: true,
        thirdPartyCookiesEnabled: true,
        useHybridComposition: true,
        // 校内站点仍有 http 页面，必须允许混合内容，否则会被 WebView 拦截。
        mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
        supportZoom: true,
        builtInZoomControls: true,
        displayZoomControls: false,
        geolocationEnabled: false,
        transparentBackground: false,
      );
    }
    return InAppWebViewSettings(
      javaScriptEnabled: true,
      domStorageEnabled: true,
      databaseEnabled: true,
      javaScriptCanOpenWindowsAutomatically: true,
      supportMultipleWindows: false,
      mediaPlaybackRequiresUserGesture: false,
      useShouldOverrideUrlLoading: true,
      useOnDownloadStart: true,
      cacheEnabled: true,
      transparentBackground: false,
      geolocationEnabled: false,
    );
  }
}

class _PortalBanner extends StatelessWidget {
  const _PortalBanner();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      width: double.infinity,
      color: theme.colorScheme.primary.withOpacity(0.07),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.info_outline_rounded,
            size: 15,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              '需先登录信息门户，再打开本页',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                color: theme.colorScheme.primary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorOverlay extends StatelessWidget {
  const _ErrorOverlay({
    required this.siteName,
    required this.alternateUrl,
    required this.onRetry,
    required this.onSwitch,
    required this.onOpenBrowser,
    required this.onCopy,
  });

  final String siteName;
  final String? alternateUrl;
  final VoidCallback onRetry;
  final VoidCallback onSwitch;
  final VoidCallback onOpenBrowser;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Positioned.fill(
      child: ColoredBox(
        color: theme.scaffoldBackgroundColor,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 48, 28, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: theme.colorScheme.error.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.wifi_off_rounded,
                  color: theme.colorScheme.error,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '「$siteName」没有加载出来',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '可能的原因：\n'
                '· 当前不在校园网，且该站点只有内网地址\n'
                '· 登录已过期，需要重新进入信息门户\n'
                '· 学校系统正在维护或临时不可用',
                textAlign: TextAlign.left,
                style: theme.textTheme.bodySmall?.copyWith(
                  height: 1.6,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: onRetry,
                  child: const Text('重新加载'),
                ),
              ),
              if (alternateUrl != null) ...<Widget>[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: onSwitch,
                    child: Text(
                      alternateUrl!.contains('ehall.njit.edu.cn')
                          ? '切换到校内地址重试'
                          : '切换到校外地址重试',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: onOpenBrowser,
                  child: const Text('用系统浏览器打开'),
                ),
              ),
              TextButton(
                onPressed: onCopy,
                child: const Text('复制页面链接'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
