import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'state/auth_controller.dart';
import 'state/chaoxing_controller.dart';
import 'state/jwgl_controller.dart';
import 'state/network_controller.dart';
import 'state/settings_controller.dart';
import 'state/weather_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final SettingsController settings = SettingsController();
  await settings.load();

  final NetworkController network = NetworkController();
  await network.loadPreference();
  network.refresh();

  final AuthController auth = AuthController();
  await auth.load();

  final ChaoxingController chaoxing = ChaoxingController();
  await chaoxing.load();

  final WeatherController weather = WeatherController();
  final JwglController jwgl = JwglController();
  await jwgl.load();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsController>.value(value: settings),
        ChangeNotifierProvider<NetworkController>.value(value: network),
        ChangeNotifierProvider<AuthController>.value(value: auth),
        ChangeNotifierProvider<ChaoxingController>.value(value: chaoxing),
        ChangeNotifierProvider<WeatherController>.value(value: weather),
        ChangeNotifierProvider<JwglController>.value(value: jwgl),
      ],
      child: const NjitPocketApp(),
    ),
  );
}
