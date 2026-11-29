import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pages/main_shell.dart';
import 'pages/onboarding_page.dart';
import 'services/cookie_service.dart';
import 'state/auth_controller.dart';
import 'state/jwgl_controller.dart';
import 'state/network_controller.dart';
import 'state/settings_controller.dart';
import 'state/weather_controller.dart';
import 'theme/app_theme.dart';

class NjitPocketApp extends StatefulWidget {
  const NjitPocketApp({super.key});

  @override
  State<NjitPocketApp> createState() => _NjitPocketAppState();
}

class _NjitPocketAppState extends State<NjitPocketApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey =
      GlobalKey<NavigatorState>();
  bool _startupRan = false;
  Timer? _networkTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _networkTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) context.read<NetworkController>().refresh();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _startupRan) return;
      _startupRan = true;
      _bootstrap();
    });
  }

  Future<void> _bootstrap() async {
    final NetworkController network = context.read<NetworkController>();
    final bool networkReady = await _ensureNetwork(network);
    if (!networkReady || !mounted) return;

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final bool onboardingDone =
        prefs.getBool('onboarding_done_v1') ?? false;

    if (!onboardingDone) {
      _navigatorKey.currentState?.push(
        MaterialPageRoute<void>(
          builder: (_) => OnboardingPage(onFinished: _startMain),
        ),
      );
      return;
    }

    await _startMain();
  }

  /// 启动时确认网络可用。
  ///
  /// 校园网直连；校外网络允许继续（教务等走 WebVPN），只有完全断网时才阻止。
  Future<bool> _ensureNetwork(NetworkController network) async {
    while (mounted) {
      await network.refresh();
      if (!mounted) return false;
      if (network.status != CampusNetwork.offline) return true;

      final BuildContext? dialogContext = _navigatorKey.currentContext;
      if (dialogContext == null) return true;
      final bool? retry = await showDialog<bool>(
        context: dialogContext,
        barrierDismissible: false,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: const Text('网络不可用'),
          content: const Text(
            '当前无法连接学校服务器。请检查是否已联网；'
            '校园网用户请连接 NJIT / NJIT-WiFi，校外用户可连接学校 VPN 后重试。',
            style: TextStyle(height: 1.6),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('退出'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('重新检测'),
            ),
          ],
        ),
      );
      if (retry != true) return false;
    }
    return false;
  }

  Future<void> _startMain() async {
    if (!mounted) return;
    final NetworkController network = context.read<NetworkController>();
    final AuthController auth = context.read<AuthController>();

    context.read<WeatherController>().load();
    await auth.ensureSession(intranet: network.onCampus);
    if (!mounted) return;
    if (auth.isLoggedIn) {
      context.read<JwglController>().autoRefresh(
            onCampus: network.onCampus,
          );
    }
  }

  @override
  void dispose() {
    _networkTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // 让 WebView 把 Cookie 落盘，避免被系统杀掉后登录态丢失。
      CookieService.flush();
    }
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<NetworkController>().refresh();
      final AuthController auth = context.read<AuthController>();
      if (auth.isLoggedIn && !auth.isBusy) {
        auth.checkSession();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeMode themeMode = context.watch<SettingsController>().themeMode;
    return MaterialApp(
      title: 'NJIT Pocket',
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      home: const MainShell(),
    );
  }
}
