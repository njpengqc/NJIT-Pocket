import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../services/cookie_service.dart';
import '../theme/app_theme.dart';

/// 学信网学籍查询：上方约 80% 为网页，底部提供启动 / 重新加载按钮。
class ChsiPage extends StatefulWidget {
  const ChsiPage({super.key});

  @override
  State<ChsiPage> createState() => _ChsiPageState();
}

class _ChsiPageState extends State<ChsiPage> {
  static const String _url = 'https://my.chsi.com.cn/archive/index.action';

  InAppWebViewController? _controller;
  bool _started = false;
  bool _loading = false;
  bool _error = false;
  double _progress = 0;

  void _start() {
    setState(() {
      _started = true;
      _loading = true;
      _error = false;
      _progress = 0;
    });
  }

  Future<void> _reload() async {
    if (!_started) {
      _start();
      return;
    }
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      await _controller?.reload();
    } catch (_) {
      // ignore
    }
  }

  @override
  void dispose() {
    CookieService.flush();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '学信网 · 学籍查询',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: <Widget>[
          if (_started)
            IconButton(
              tooltip: '刷新',
              onPressed: _reload,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              flex: 8,
              child: _started ? _buildWebView(theme) : _buildPlaceholder(theme),
            ),
            Expanded(
              flex: 2,
              child: _buildBottom(theme),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholder(ThemeData theme) {
    return Container(
      width: double.infinity,
      color: AppTheme.cardColor(context),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            Icons.verified_user_rounded,
            size: 52,
            color: theme.colorScheme.primary.withOpacity(0.75),
          ),
          const SizedBox(height: 14),
          Text(
            '学信网学籍查询',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '点击下方「启动学信网」打开学籍查询页面',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWebView(ThemeData theme) {
    return Stack(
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
            useShouldOverrideUrlLoading: false,
            supportZoom: true,
            builtInZoomControls: true,
            displayZoomControls: false,
            mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
            transparentBackground: false,
          ),
          onWebViewCreated: (InAppWebViewController controller) {
            _controller = controller;
          },
          onLoadStart: (_, __) {
            if (!mounted) return;
            setState(() {
              _loading = true;
              _error = false;
            });
          },
          onLoadStop: (_, __) {
            if (!mounted) return;
            setState(() {
              _loading = false;
              _progress = 1;
            });
          },
          onProgressChanged: (_, int progress) {
            if (!mounted) return;
            setState(() {
              _progress = progress / 100;
              if (progress >= 100) _loading = false;
            });
          },
          onReceivedError: (_, WebResourceRequest request, __) {
            if (request.isForMainFrame == true && mounted) {
              setState(() {
                _error = true;
                _loading = false;
              });
            }
          },
        ),
        if (_loading)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              value: _progress > 0 && _progress < 1 ? _progress : null,
              minHeight: 2,
            ),
          ),
        if (_error)
          Positioned.fill(
            child: ColoredBox(
              color: theme.scaffoldBackgroundColor,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 40,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: 10),
                  const Text('学信网页面没有加载出来'),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _reload,
                    child: const Text('重新加载'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBottom(ThemeData theme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        border: Border(
          top: BorderSide(color: AppTheme.borderColor(context)),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '学信网需要登录学信档案账号，登录状态由学信网保存。',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10.5,
              height: 1.4,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _started ? _reload : _start,
            icon: Icon(
              _started ? Icons.refresh_rounded : Icons.open_in_new_rounded,
              size: 18,
            ),
            label: Text(_started ? '重新加载学信网' : '启动学信网'),
          ),
        ],
      ),
    );
  }
}
