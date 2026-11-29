import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_info.dart';
import '../services/calendar_service.dart';
import '../services/launcher_service.dart';
import '../state/auth_controller.dart';
import '../state/network_controller.dart';
import '../state/settings_controller.dart';
import '../state/weather_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/update_dialog.dart';
import 'changelog_page.dart';
import 'login_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final SettingsController settings = context.watch<SettingsController>();
    final AuthController auth = context.watch<AuthController>();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '设置',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: <Widget>[
          const _SectionTitle('外观'),
          _Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '主题模式',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: const <ButtonSegment<ThemeMode>>[
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.system,
                          label: Text('跟随系统'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.light,
                          label: Text('浅色'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.dark,
                          label: Text('深色'),
                        ),
                      ],
                      selected: <ThemeMode>{settings.themeMode},
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      onSelectionChanged: (Set<ThemeMode> selection) {
                        if (selection.isEmpty) return;
                        settings.setThemeMode(selection.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const _SectionTitle('账号'),
          _Card(
            child: ListTile(
              leading: Icon(
                auth.isLoggedIn
                    ? Icons.verified_user_rounded
                    : Icons.person_outline_rounded,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(
                auth.isLoggedIn ? '信息门户已登录' : '未登录信息门户',
                style: const TextStyle(fontSize: 14.5),
              ),
              subtitle: Text(
                auth.isLoggedIn
                    ? '${auth.username ?? '已保存账号'} · 登录状态保存在本地 Cookie'
                    : '登录后，教务等系统免二次输入',
                style: const TextStyle(fontSize: 11.5, height: 1.4),
              ),
              trailing: auth.isLoggedIn
                  ? TextButton(
                      onPressed: () => auth.logout(),
                      child: const Text('退出'),
                    )
                  : FilledButton(
                      onPressed: () => _openLogin(context),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      child: const Text('登录', style: TextStyle(fontSize: 12.5)),
                    ),
            ),
          ),
          const _SectionTitle('校园网络'),
          Consumer<NetworkController>(
            builder: (BuildContext context, NetworkController network, _) {
              return _Card(
                child: Column(
                  children: <Widget>[
                    ListTile(
                      leading: Icon(
                        network.status == CampusNetwork.intranet
                            ? Icons.wifi_rounded
                            : network.status == CampusNetwork.extranet
                                ? Icons.signal_cellular_alt_rounded
                                : Icons.wifi_off_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(network.status.label),
                      subtitle: Text(
                        network.status == CampusNetwork.intranet
                            ? '信息门户等入口将使用 ehall.njit.edu.cn 内网地址'
                            : network.status == CampusNetwork.extranet
                                ? '信息门户将使用 ehallsdp.njit.edu.cn 外网地址'
                                : '请检查网络后重新检测',
                        style: const TextStyle(fontSize: 11.5, height: 1.4),
                      ),
                    ),
                    const Divider(indent: 16, endIndent: 16, height: 1),
                    ListTile(
                      dense: true,
                      title: const Text('重新检测', style: TextStyle(fontSize: 13.5)),
                      subtitle: Text(
                        _checkedLabel(network.checkedAt),
                        style: const TextStyle(fontSize: 11),
                      ),
                      trailing: const Icon(Icons.refresh_rounded, size: 19),
                      onTap: network.status == CampusNetwork.checking
                          ? null
                          : () => network.refresh(),
                    ),
                    const Divider(indent: 16, endIndent: 16, height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '网络判断方式',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<NetworkPreference>(
                              segments: const <ButtonSegment<NetworkPreference>>[
                                ButtonSegment<NetworkPreference>(
                                  value: NetworkPreference.auto,
                                  label: Text('自动'),
                                ),
                                ButtonSegment<NetworkPreference>(
                                  value: NetworkPreference.intranet,
                                  label: Text('强制内网'),
                                ),
                                ButtonSegment<NetworkPreference>(
                                  value: NetworkPreference.extranet,
                                  label: Text('强制外网'),
                                ),
                              ],
                              selected: <NetworkPreference>{network.preference},
                              showSelectedIcon: false,
                              style: const ButtonStyle(
                                visualDensity: VisualDensity.compact,
                              ),
                              onSelectionChanged:
                                  (Set<NetworkPreference> selection) {
                                if (selection.isEmpty) return;
                                network.setPreference(selection.first);
                              },
                            ),
                          ),
                          if (network.detail != null) ...<Widget>[
                            const SizedBox(height: 10),
                            Text(
                              network.detail!,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    fontSize: 10.5,
                                    height: 1.4,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const _SectionTitle('登录与隐私'),
          _Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.lock_outline_rounded),
                  title: const Text('清除登录数据', style: TextStyle(fontSize: 14.5)),
                  subtitle: const Text(
                    '清空所有站点的 Cookie 与网页存储',
                    style: TextStyle(fontSize: 11.5, height: 1.4),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: () => _confirmClear(context),
                ),
                const Divider(indent: 16, endIndent: 16, height: 1),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Text(
                    '学号与密码只在登录时使用一次，由 App 填入学校统一身份认证页面，'
                    '不会保存、不会上传到第三方。登录状态保存在系统 WebView 的本地 Cookie 中，'
                    '卸载 App 或清除数据后失效。',
                    style: TextStyle(fontSize: 11.5, height: 1.6),
                  ),
                ),
              ],
            ),
          ),
          const _SectionTitle('存储'),
          const _Card(child: _CacheTile()),
          const _SectionTitle('更新'),
          _Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.system_update_alt_rounded),
                  title: const Text('检查更新', style: TextStyle(fontSize: 14.5)),
                  subtitle: Text(
                    'v${AppInfo.version} (${AppInfo.channel})',
                    style: const TextStyle(fontSize: 11.5, height: 1.4),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: () => _checkUpdate(context),
                ),
                const Divider(indent: 16, endIndent: 16, height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.science_outlined),
                  title: const Text('接收预览版更新', style: TextStyle(fontSize: 14.5)),
                  subtitle: const Text(
                    '开启后可检查 1.0.1 等 Pre-release 版本',
                    style: TextStyle(fontSize: 11.5, height: 1.4),
                  ),
                  value: settings.previewUpdates,
                  onChanged: (bool value) => settings.setPreviewUpdates(value),
                ),
              ],
            ),
          ),
          const _SectionTitle('关于'),
          _Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('NJIT Pocket', style: TextStyle(fontSize: 14.5)),
                  subtitle: Text(
                    'v${AppInfo.version} (${AppInfo.channel}) · 非官方客户端',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const Divider(indent: 16, endIndent: 16, height: 1),
                ListTile(
                  leading: const Icon(Icons.history_rounded),
                  title: const Text('更新日志', style: TextStyle(fontSize: 14.5)),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ChangelogPage(),
                    ),
                  ),
                ),
                const Divider(indent: 16, endIndent: 16, height: 1),
                ListTile(
                  leading: const Icon(Icons.feedback_outlined),
                  title: const Text('使用反馈', style: TextStyle(fontSize: 14.5)),
                  subtitle: const Text(
                    'GitHub Issues 或邮件联系作者',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: () => _showFeedback(context),
                ),
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: const Text('免责声明', style: TextStyle(fontSize: 14.5)),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: () => _showDisclaimer(context),
                ),
                const Divider(indent: 16, endIndent: 16, height: 1),
                ListTile(
                  leading: const Icon(Icons.code_rounded),
                  title: const Text('GitHub 仓库', style: TextStyle(fontSize: 14.5)),
                  subtitle: const Text(
                    'github.com/njpengqc/NJIT-Pocket',
                    style: TextStyle(fontSize: 11),
                  ),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                  onTap: () => LauncherService.openExternal(
                    'https://github.com/njpengqc/NJIT-Pocket',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'NJIT Pocket · 数据来自学校官方系统',
              style: TextStyle(
                fontSize: 10.5,
                color: Theme.of(context)
                    .colorScheme
                    .onSurfaceVariant
                    .withOpacity(0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _checkedLabel(DateTime? time) {
    if (time == null) return '尚未检测';
    final String hh = time.hour.toString().padLeft(2, '0');
    final String mm = time.minute.toString().padLeft(2, '0');
    return '上次检测 ${time.month}月${time.day}日 $hh:$mm';
  }

  Future<void> _openLogin(BuildContext context) async {
    final bool intranet = context.read<NetworkController>().onCampus;
    final bool? ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => LoginPage(intranet: intranet),
      ),
    );
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('信息门户已登录')),
      );
    }
  }

  void _checkUpdate(BuildContext context) {
    final bool preview = context.read<SettingsController>().previewUpdates;
    showDialog<void>(
      context: context,
      builder: (_) => UpdateDialog(includePrerelease: preview),
    );
  }

  void _showFeedback(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.bug_report_outlined),
                title: const Text('在 GitHub 提交 Issue'),
                subtitle: const Text(
                  '适合功能建议与可复现的问题',
                  style: TextStyle(fontSize: 11),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  LauncherService.openExternal(
                    'https://github.com/njpengqc/NJIT-Pocket/issues/new',
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.mail_outline_rounded),
                title: const Text('发送邮件'),
                subtitle: const Text(
                  'njpengyo@qq.com',
                  style: TextStyle(fontSize: 11),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  LauncherService.openExternal(
                    'mailto:njpengyo@qq.com?subject=NJIT%20Pocket%20%E5%8F%8D%E9%A6%88',
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('清除登录数据？'),
        content: const Text(
          '所有站点都需要重新登录。已有的离线缓存、网页本地存储也会一并清空，此操作不可撤销。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await context.read<AuthController>().logout();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('登录数据已清除')),
    );
  }

  void _showDisclaimer(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('免责声明'),
        content: const Text(AppInfo.disclaimer, style: TextStyle(height: 1.6)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }
}

class _CacheTile extends StatefulWidget {
  const _CacheTile();

  @override
  State<_CacheTile> createState() => _CacheTileState();
}

class _CacheTileState extends State<_CacheTile> {
  int _bytes = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final int images = await CalendarService.instance.cacheSizeBytes();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final int weather =
        (prefs.getString('weather_cache_v1') ?? '').codeUnits.length;
    if (!mounted) return;
    setState(() {
      _bytes = images + weather;
      _loading = false;
    });
  }

  Future<void> _clear() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('清理缓存？'),
        content: const Text('将删除已缓存的校历图片与天气数据，不会影响登录状态。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await CalendarService.instance.clearImageCache();
    if (!mounted) return;
    await context.read<WeatherController>().clearCache();
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('缓存已清理')),
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.cleaning_services_outlined),
      title: const Text('清理缓存', style: TextStyle(fontSize: 14.5)),
      subtitle: Text(
        _loading ? '缓存大小计算中…' : '当前缓存 ${_formatSize(_bytes)}',
        style: const TextStyle(fontSize: 11.5, height: 1.4),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: _clear,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 9),
      child: Text(
        title,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
