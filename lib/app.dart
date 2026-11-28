import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'pages/home_page.dart';
import 'state/settings_controller.dart';
import 'theme/app_theme.dart';

class NjitPocketApp extends StatelessWidget {
  const NjitPocketApp({super.key});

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
