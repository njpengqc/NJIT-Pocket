import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'pages/home_page.dart';
import 'pages/login_page.dart';
import 'services/cookie_service.dart';
import 'state/auth_controller.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _startupRan) return;
      _startupRan = true;
      _bootstrap();
    });
  }

  Future<void> _bootstrap() async {
    final WeatherController weather = context.read<WeatherController>();
    final NetworkController network = context.read<NetworkController>();
    final AuthController auth = context.read<AuthController>();

    // 初始化阶段请求定位权限，然后加载天气。
    await weather.requestLocationPermission();
    if (!mounted) return;
    weather.load();

    await auth.ensureSession(intranet: network.onCampus);
    if (!mounted) return;

    // 登录信息门户作为初始化步骤：未登录时主动引导，允许用户返回跳过。
    if (!auth.isLoggedIn) {
      _navigatorKey.currentState?.push(
        MaterialPageRoute<bool>(
          builder: (_) => LoginPage(intranet: network.onCampus),
        ),
      );
    }
  }

  @override
  void dispose() {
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
      home: const HomePage(),
    );
  }
}
