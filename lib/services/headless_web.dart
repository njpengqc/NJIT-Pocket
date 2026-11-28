import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' show Size;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// 无界面 WebView 的通用配置：用于读取登录页、抓取校历等后台任务。
InAppWebViewSettings headlessWebSettings({bool multipleWindows = false}) {
  if (Platform.isAndroid) {
    return InAppWebViewSettings(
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
