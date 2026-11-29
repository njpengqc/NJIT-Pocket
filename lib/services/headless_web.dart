import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' show Size;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// 无界面 WebView 的通用配置：用于读取登录页、抓取校历等后台任务。
///
/// 学校门户和教务都是 PC 页面。用手机 UA 打开门户时会渲染成移动版，
/// 左侧「可用应用」和应用列表会消失，导致找不到教务入口。
const String headlessDesktopUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

InAppWebViewSettings headlessWebSettings({bool multipleWindows = false}) {
  if (Platform.isAndroid) {
    return InAppWebViewSettings(
      userAgent: headlessDesktopUserAgent,
      javaScriptEnabled: true,
      domStorageEnabled: true,
      databaseEnabled: true,
      useShouldOverrideUrlLoading: false,
      cacheEnabled: true,
      thirdPartyCookiesEnabled: true,
      useHybridComposition: true,
      mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
      supportMultipleWindows: multipleWindows,
      javaScriptCanOpenWindowsAutomatically: true,
      transparentBackground: false,
    );
  }
  return InAppWebViewSettings(
    userAgent: headlessDesktopUserAgent,
    javaScriptEnabled: true,
    domStorageEnabled: true,
    databaseEnabled: true,
    useShouldOverrideUrlLoading: false,
    cacheEnabled: true,
    supportMultipleWindows: multipleWindows,
    javaScriptCanOpenWindowsAutomatically: true,
    transparentBackground: false,
  );
}

/// 打开一个不可见的 WebView，等待首屏加载后执行 [action]，随后自动销毁。
Future<T?> runHeadlessPage<T>({
  required String url,
  required Future<T?> Function(InAppWebViewController controller) action,
  Duration timeout = const Duration(seconds: 30),
}) async {
  final Completer<void> loaded = Completer<void>();
  InAppWebViewController? controller;

  final HeadlessInAppWebView headless = HeadlessInAppWebView(
    initialSize: const Size(390, 844),
    initialUrlRequest: URLRequest(url: WebUri(url)),
    initialSettings: headlessWebSettings(),
    onWebViewCreated: (InAppWebViewController webController) {
      controller = webController;
    },
    onLoadStop: (InAppWebViewController webController, WebUri? currentUrl) {
      if (!loaded.isCompleted) loaded.complete();
    },
    onReceivedError: (
      InAppWebViewController webController,
      WebResourceRequest request,
      WebResourceError error,
    ) {
      if (request.isForMainFrame == true && !loaded.isCompleted) {
        loaded.complete();
      }
    },
  );

  try {
    await headless.run();
    await loaded.future.timeout(timeout);
    // 给页面里的 JS 框架（门户、CAS）留出渲染时间。
    await Future<void>.delayed(const Duration(milliseconds: 900));
    final InAppWebViewController? web = controller ?? headless.webViewController;
    if (web == null) return null;
    return await action(web).timeout(timeout);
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
