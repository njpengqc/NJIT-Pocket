import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'pages/home_page.dart';
import 'services/cookie_service.dart';
import 'state/auth_controller.dart';
import 'state/settings_controller.dart';
import 'theme/app_theme.dart';

class NjitPocketApp extends StatefulWidget {
  const NjitPocketApp({super.key});

  @override
  State<NjitPocketApp> createState() => _NjitPocketAppState();
}

class _NjitPocketAppState extends State<NjitPocketApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AuthController>().ensureSession();
    });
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
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      home: const HomePage(),
    );
  }
}
