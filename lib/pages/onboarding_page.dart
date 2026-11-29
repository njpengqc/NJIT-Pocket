import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/location_service.dart';
import '../state/auth_controller.dart';
import '../state/network_controller.dart';
import '../theme/app_theme.dart';
import 'login_page.dart';

/// 首次启动的初始化卡片：定位权限、信息门户登录、完成设置。
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  bool _locationRequested = false;
  bool _locationGranted = false;
  bool _requestingLocation = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _requestLocation();
    });
  }

  Future<void> _requestLocation() async {
    if (_requestingLocation) return;
    setState(() => _requestingLocation = true);
    final bool granted = await LocationService.requestPermission();
    if (!mounted) return;
    setState(() {
      _requestingLocation = false;
      _locationRequested = true;
      _locationGranted = granted;
    });
  }

  Future<void> _openLogin() async {
    final bool intranet = context.read<NetworkController>().onCampus;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => LoginPage(intranet: intranet),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _finish() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_done_v1', true);
    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AuthController auth = context.watch<AuthController>();

    return Scaffold(
      body: CustomScrollView(
        slivers: <Widget>[
          SliverToBoxAdapter(
            child: Container(
              decoration: const BoxDecoration(
                gradient: AppTheme.headerGradient,
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(30)),
              ),
              padding: EdgeInsets.fromLTRB(
                24,
                MediaQuery.viewPaddingOf(context).top + 36,
                24,
                30,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Image.asset(
                    'assets/branding/mark_white.png',
                    width: 54,
                    height: 54,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.school_rounded,
                      color: Colors.white,
                      size: 44,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    '欢迎使用 NJIT Pocket',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '先完成两项简单设置，之后打开就能直接使用。',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.78),
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
            sliver: SliverList(
              delegate: SliverChildListDelegate(<Widget>[
                _SetupCard(
                  index: 1,
                  icon: Icons.my_location_rounded,
                  title: '定位与天气',
                  description: '用于显示当前位置的实时天气；拒绝后使用江宁校区默认位置。',
                  trailing: _locationRequested && _locationGranted
                      ? const _DoneBadge()
                      : _requestingLocation
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : TextButton(
                              onPressed: _requestLocation,
                              child: const Text('授权'),
                            ),
                  footer: _locationRequested && !_locationGranted
                      ? Text(
                          '未授权，将使用南京工程学院江宁校区坐标',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 10.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : null,
                ),
                const SizedBox(height: 12),
                _SetupCard(
                  index: 2,
                  icon: Icons.account_circle_rounded,
                  title: '信息门户登录',
                  description: '登录一次后，教务、报修等系统共享登录态；也可以稍后再登录。',
                  trailing: auth.isLoggedIn
                      ? const _DoneBadge()
                      : TextButton(
                          onPressed: _openLogin,
                          child: const Text('登录'),
                        ),
                  footer: auth.isLoggedIn
                      ? Text(
                          '已登录：${auth.username ?? '信息门户账号'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 10.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : null,
                ),
                const SizedBox(height: 12),
                _SetupCard(
                  index: 3,
                  icon: Icons.check_circle_rounded,
                  title: '开始使用',
                  description: '设置会保存在本机，之后可以在「我的」中随时修改。',
                  trailing: FilledButton(
                    onPressed: _finish,
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('完成'),
                  ),
                ),
                const SizedBox(height: 18),
                Center(
                  child: TextButton(
                    onPressed: _finish,
                    child: Text(
                      '跳过，直接进入',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _SetupCard extends StatelessWidget {
  const _SetupCard({
    required this.index,
    required this.icon,
    required this.title,
    required this.description,
    required this.trailing,
    this.footer,
  });

  final int index;
  final IconData icon;
  final String title;
  final String description;
  final Widget trailing;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$index',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Icon(icon, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              trailing,
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 42),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    height: 1.55,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (footer != null) ...<Widget>[
                  const SizedBox(height: 5),
                  footer!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DoneBadge extends StatelessWidget {
  const _DoneBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF16A34A).withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.check_rounded, size: 13, color: Color(0xFF16A34A)),
          SizedBox(width: 3),
          Text(
            '已完成',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF16A34A),
            ),
          ),
        ],
      ),
    );
  }
}
