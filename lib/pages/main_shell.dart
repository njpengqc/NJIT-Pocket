import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/auth_controller.dart';
import '../state/network_controller.dart';
import 'home_page.dart';
import 'info_page.dart';
import 'profile_page.dart';
import 'timetable_page.dart';

/// 底部导航容器：入口 / 课表 / 信息 / 我的。
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  NetworkController? _network;
  bool _lastOnCampus = false;

  late final List<Widget> _pages = <Widget>[
    HomePage(onOpenSettings: () => _select(3)),
    const TimetablePage(),
    const InfoPage(),
    const ProfilePage(),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final NetworkController network = context.read<NetworkController>();
    if (identical(network, _network)) return;
    _network?.removeListener(_onNetworkChanged);
    _network = network;
    _lastOnCampus = network.onCampus;
    network.addListener(_onNetworkChanged);
  }

  void _onNetworkChanged() {
    final NetworkController? network = _network;
    if (network == null || !mounted) return;
    if (network.onCampus == _lastOnCampus) return;
    _lastOnCampus = network.onCampus;
    final AuthController auth = context.read<AuthController>();
    if (auth.isLoggedIn) {
      auth.ensureForNetwork(network.onCampus);
    }
  }

  @override
  void dispose() {
    _network?.removeListener(_onNetworkChanged);
    super.dispose();
  }

  void _select(int index) {
    if (_index == index) return;
    setState(() => _index = index);
    if (index == 3) {
      final AuthController auth = context.read<AuthController>();
      if (auth.isLoggedIn && !auth.isBusy) auth.checkSession();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuthController auth = context.watch<AuthController>();
    final bool showLoginBadge = !auth.isLoggedIn;
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        height: 66,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: <NavigationDestination>[
          const NavigationDestination(
            icon: Icon(Icons.grid_view_rounded),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: '入口',
          ),
          const NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month_rounded),
            label: '课表',
          ),
          const NavigationDestination(
            icon: Icon(Icons.notifications_none_rounded),
            selectedIcon: Icon(Icons.notifications_rounded),
            label: '信息',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: showLoginBadge,
              smallSize: 8,
              child: const Icon(Icons.person_outline_rounded),
            ),
            selectedIcon: Badge(
              isLabelVisible: showLoginBadge,
              smallSize: 8,
              child: const Icon(Icons.person_rounded),
            ),
            label: auth.sessionExpired ? '我的 • 已过期' : '我的',
          ),
        ],
      ),
    );
  }
}
