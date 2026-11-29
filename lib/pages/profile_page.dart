import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/auth_controller.dart';
import '../state/jwgl_controller.dart';
import '../state/network_controller.dart';
import '../theme/app_theme.dart';
import 'login_page.dart';
import 'jwgl_login_page.dart';
import 'settings_page.dart';
import 'training_plan_page.dart';

/// 我的：学生个人信息；设置移到右上角入口。
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final AuthController auth = context.read<AuthController>();
      if (auth.isLoggedIn) {
        context.read<JwglController>().loadProfile(
              onCampus: context.read<NetworkController>().onCampus,
            );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AuthController auth = context.watch<AuthController>();
    final JwglController jwgl = context.watch<JwglController>();
    final profile = jwgl.profile;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '我的',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: <Color>[
                  theme.colorScheme.primary,
                  theme.colorScheme.primary.withOpacity(0.72),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 27,
                  backgroundColor: Colors.white.withOpacity(0.18),
                  child: Text(
                    auth.isLoggedIn
                        ? (auth.username?.isNotEmpty == true
                            ? auth.username!.substring(0, 1)
                            : 'N')
                        : 'N',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        auth.isLoggedIn
                            ? (profile?.name.isNotEmpty == true
                                ? profile!.name
                                : (auth.username ?? '信息门户账号'))
                            : '未登录',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        auth.sessionExpired
                            ? '登录已过期，请重新登录信息门户'
                            : auth.isLoggedIn
                                ? '信息门户已登录 · 学号 / 账号'
                                : '登录后可同步教务与个人信息',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.76),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!auth.isLoggedIn)
                  FilledButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<bool>(
                        builder: (_) => LoginPage(
                          intranet: context.read<NetworkController>().onCampus,
                        ),
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: theme.colorScheme.primary,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('登录', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (auth.sessionExpired) ...<Widget>[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFDC2626).withOpacity(0.25),
                ),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 17,
                    color: Color(0xFFDC2626),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '登录已过期，请重新登录以继续使用教务与报修。',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.45,
                        color: Color(0xFFB91C1C),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<bool>(
                        builder: (_) => LoginPage(
                          intranet: context.read<NetworkController>().onCampus,
                        ),
                      ),
                    ),
                    child: const Text('重新登录', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: <Widget>[
              Text(
                '学籍信息',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '后续从教务同步',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            decoration: BoxDecoration(
              color: AppTheme.cardColor(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Column(
              children: <Widget>[
                _InfoRow(label: '姓名', value: profile?.name ?? '待同步'),
                _InfoRow(label: '学院', value: profile?.college ?? '待同步'),
                _InfoRow(label: '专业', value: profile?.major ?? '待同步'),
                _InfoRow(label: '班级', value: profile?.className ?? '待同步'),
                _InfoRow(
                  label: '学号',
                  value: profile?.studentId?.isNotEmpty == true
                      ? profile!.studentId
                      : (auth.username ?? '未登录'),
                  last: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: jwgl.loadingProfile ? null : _syncProfile,
            icon: jwgl.loadingProfile
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded, size: 18),
            label: Text(
              jwgl.loadingProfile ? '正在从教务获取…' : '从教务同步学籍信息',
            ),
          ),
          if (jwgl.profileError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                jwgl.profileError!,
                style: TextStyle(
                  fontSize: 10.5,
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          if (jwgl.profileError?.contains('教务登录') == true)
            TextButton.icon(
              onPressed: _openJwglLogin,
              icon: const Icon(Icons.login_rounded, size: 17),
              label: const Text('登录教务系统'),
            ),
          const SizedBox(height: 10),
          _LinkTile(
            icon: Icons.description_outlined,
            title: '培养方案',
            subtitle: '查看教务培养方案与课程要求',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const TrainingPlanPage(),
              ),
            ),
          ),
          const SizedBox(height: 22),
          _LinkTile(
            icon: Icons.settings_rounded,
            title: '设置与关于',
            subtitle: '主题、网络、缓存、检查更新',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
            ),
          ),
          if (auth.isLoggedIn) ...<Widget>[
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => auth.logout(),
              child: Text(
                '退出信息门户登录',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
  Future<void> _syncProfile() async {
    final AuthController auth = context.read<AuthController>();
    if (!auth.isLoggedIn) {
      final bool? ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => LoginPage(
            intranet: context.read<NetworkController>().onCampus,
          ),
        ),
      );
      if (!mounted || ok != true) return;
    }
    await context.read<JwglController>().loadProfile(
          onCampus: context.read<NetworkController>().onCampus,
          force: true,
        );
  }

  Future<void> _openJwglLogin() async {
    final bool onCampus = context.read<NetworkController>().onCampus;
    final bool? ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => JwglLoginPage(onCampus: onCampus),
      ),
    );
    if (!mounted || ok != true) return;
    await context.read<JwglController>().loadProfile(
          onCampus: onCampus,
          force: true,
        );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.last = false,
  });

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(
                  color: AppTheme.borderColor(context),
                  width: 0.6,
                ),
              ),
      ),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: AppTheme.cardColor(context),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderColor(context)),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: theme.colorScheme.onSurfaceVariant.withOpacity(0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
