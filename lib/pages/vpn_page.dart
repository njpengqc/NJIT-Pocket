import 'dart:async';

import 'package:flutter/material.dart';

import '../services/cookie_service.dart';
import '../services/credential_store.dart';
import '../services/launcher_service.dart';
import '../theme/app_theme.dart';
import 'login_page.dart';

/// 校外访问：准备信息门户账号并检测 EnAgent VPN 状态。
class VpnPage extends StatefulWidget {
  const VpnPage({super.key});

  @override
  State<VpnPage> createState() => _VpnPageState();
}

class _VpnPageState extends State<VpnPage> {
  static const String _downloadUrl =
      'https://ensdp.njit.edu.cn/enlink/static/download/index.html';
  static const List<String> _packages = <String>[
    'com.Enlink.sdp',
    'com.sangfor.enapp',
    'com.sangfor.enagent',
    'com.sangfor.vpn.client.phone',
    'com.sangfor.easyconnect',
  ];

  String? _username;
  String? _password;
  bool _vpnActive = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _check();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  Future<void> _load() async {
    final SavedCredential? saved = await CredentialStore.read();
    if (!mounted) return;
    setState(() {
      _username = saved?.username;
      _password = saved?.password;
    });
  }

  Future<void> _check() async {
    final bool active = await CookieService.isVpnActive();
    if (!mounted) return;
    setState(() => _vpnActive = active);
  }

  Future<void> _openClient() async {
    for (final String package in _packages) {
      if (await LauncherService.openPackage(package)) return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('未安装 EnAPP 客户端，请先下载安装')),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'VPN 校外访问',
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
                  theme.colorScheme.primary.withOpacity(0.7),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      _vpnActive
                          ? Icons.lock_rounded
                          : Icons.lock_open_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _vpnActive ? 'VPN 已连接' : 'VPN 未连接',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '服务器：ensdp.njit.edu.cn\n端口：443',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 11.5,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withOpacity(0.35)),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => LauncherService.copy(
                        context,
                        'ensdp.njit.edu.cn',
                        message: '服务器地址已复制',
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 13),
                      label: const Text(
                        '复制服务器',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withOpacity(0.35)),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => LauncherService.copy(
                        context,
                        '443',
                        message: '端口已复制',
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 13),
                      label: const Text(
                        '复制端口',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            '账号准备',
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.cardColor(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Column(
              children: <Widget>[
                _row('账号', _username ?? '未保存'),
                _row('密码', _password == null ? '未保存' : '••••••••'),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _username == null
                            ? null
                            : () => LauncherService.copy(
                                  context,
                                  _username!,
                                  message: '账号已复制',
                                ),
                        child: const Text('复制账号'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _password == null
                            ? null
                            : () => LauncherService.copy(
                                  context,
                                  _password!,
                                  message: '密码已复制',
                                ),
                        child: const Text('复制密码'),
                      ),
                    ),
                  ],
                ),
                if (_username == null)
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<bool>(
                        builder: (_) => const LoginPage(),
                      ),
                    ),
                    child: const Text(
                      '先去登录信息门户',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            '连接步骤',
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.cardColor(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Text(
              '1. 下载并安装学校 EnAPP 客户端；\n'
              '2. 在客户端中填写服务器 ensdp.njit.edu.cn、端口 443；\n'
              '3. 使用信息门户账号登录，连接成功后返回本页会显示「VPN 已连接」。\n\n'
              '受学校客户端限制，VPN 隧道由 EnAPP 建立；本页负责账号准备、客户端启动与连接状态检测。',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                height: 1.7,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _openClient,
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('打开 EnAPP'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => LauncherService.openExternal(_downloadUrl),
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('下载 EnAPP 客户端'),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 44,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
