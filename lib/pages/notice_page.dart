import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/chaoxing_service.dart';
import '../services/credential_store.dart';
import '../state/chaoxing_controller.dart';
import '../theme/app_theme.dart';

/// 学习通通知：首次登录后手动刷新，本地缓存，低频限制由冷静期控制。
class NoticePage extends StatefulWidget {
  const NoticePage({super.key});

  @override
  State<NoticePage> createState() => _NoticePageState();
}

class _NoticePageState extends State<NoticePage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _userController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  Timer? _ticker;
  bool _obscure = true;
  bool _remember = true;
  bool _loadingSaved = true;

  @override
  void initState() {
    super.initState();
    _loadSaved();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _loadSaved() async {
    final String? user = await CredentialStore.readValue('xxt_user');
    final String? pass = await CredentialStore.readValue('xxt_pass');
    if (!mounted) return;
    setState(() {
      _userController.text = user ?? '';
      _passwordController.text = pass ?? '';
      _remember = user != null;
      _loadingSaved = false;
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _userController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final ChaoxingController controller = context.read<ChaoxingController>();
    await controller.login(
      _userController.text.trim(),
      _passwordController.text,
      remember: _remember,
    );
    if (!mounted) return;
    if (controller.isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('登录成功，已获取通知')),
      );
    } else if (controller.message != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(controller.message!)),
      );
    }
  }

  Future<void> _refresh() async {
    final ChaoxingController controller = context.read<ChaoxingController>();
    final bool ok = await controller.refresh();
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已更新 ${controller.notices.length} 条通知')),
      );
    } else if (controller.message != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(controller.message!)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ChaoxingController controller = context.watch<ChaoxingController>();
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '学习通通知',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新',
            onPressed: controller.isBusy || !controller.isLoggedIn
                ? null
                : _refresh,
            icon: controller.isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 21),
          ),
          PopupMenuButton<int>(
            tooltip: '更多',
            onSelected: (int value) async {
              if (value == -1) {
                await controller.logout();
                if (mounted) {
                  _passwordController.clear();
                }
                return;
              }
              await controller.setCooldown(value);
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<int>>[
              const PopupMenuItem<int>(
                enabled: false,
                child: Text('刷新冷静期'),
              ),
              for (final int minutes in <int>[1, 5, 15, 30])
                CheckedPopupMenuItem<int>(
                  value: minutes,
                  checked: controller.cooldownMinutes == minutes,
                  child: Text('$minutes 分钟'),
                ),
              const PopupMenuDivider(),
              const PopupMenuItem<int>(
                value: -1,
                child: Text('退出学习通账号'),
              ),
            ],
          ),
        ],
      ),
      body: controller.isLoggedIn
          ? _buildList(controller, theme)
          : _buildLogin(controller, theme),
    );
  }

  Widget _buildLogin(ChaoxingController controller, ThemeData theme) {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 32),
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E88E5).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.notifications_active_rounded,
                  color: Color(0xFF1E88E5),
                  size: 27,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '登录学习通',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '只读取待办与通知，不会提交作业或参与考试',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (_loadingSaved)
            const LinearProgressIndicator(minHeight: 2),
          TextFormField(
            controller: _userController,
            keyboardType: TextInputType.text,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            decoration: _decoration(context, '手机号 / 学号', Icons.person_outline),
            validator: (String? value) =>
                (value == null || value.trim().isEmpty) ? '请输入学习通账号' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _login(),
            decoration: _decoration(
              context,
              '密码',
              Icons.lock_outline,
              suffix: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 19,
                ),
              ),
            ),
            validator: (String? value) =>
                (value == null || value.isEmpty) ? '请输入密码' : null,
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Checkbox(
                value: _remember,
                visualDensity: VisualDensity.compact,
                onChanged: (bool? value) =>
                    setState(() => _remember = value ?? false),
              ),
              Expanded(
                child: Text(
                  '记住账号密码（系统安全存储）',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          if (controller.message != null) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.error.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                controller.message!,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            height: 46,
            child: FilledButton(
              onPressed: controller.isBusy ? null : _login,
              child: controller.isBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('登录并获取通知'),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.cardColor(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Text(
              '账号密码使用 Android Keystore 加密保存在本机，仅用于登录学习通；'
              '若遇到验证码或二次验证，请先在浏览器中登录一次再试。',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                height: 1.6,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(ChaoxingController controller, ThemeData theme) {
    final Duration remaining = controller.cooldownRemaining;
    final String updated = controller.lastRefresh == null
        ? '尚未刷新'
        : '更新于 ${_formatTime(controller.lastRefresh!)}';

    return Column(
      children: <Widget>[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          color: AppTheme.cardColor(context),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.cloud_done_rounded,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$updated · 共 ${controller.notices.length} 条',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (remaining > Duration.zero)
                Text(
                  '冷却 ${_formatDuration(remaining)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        if (controller.isStale)
          Container(
            width: double.infinity,
            color: const Color(0xFFF59E0B).withOpacity(0.12),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.schedule_rounded,
                  size: 15,
                  color: Color(0xFFB45309),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    '数据已超过 6 小时未更新，可能已过期，请点击右上角刷新',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: const Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: controller.notices.isEmpty
              ? _buildEmpty(theme)
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    itemCount: controller.notices.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (BuildContext context, int index) {
                      final XxtNotice notice = controller.notices[index];
                      return _NoticeTile(notice: notice);
                    },
                  ),
                ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
          child: Text(
            '仅在手动刷新时访问学习通，App 不会后台定时抓取',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10.5,
              color: theme.colorScheme.onSurfaceVariant.withOpacity(0.8),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty(ThemeData theme) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(28, 60, 28, 28),
      children: <Widget>[
        Icon(
          Icons.notifications_none_rounded,
          size: 44,
          color: theme.colorScheme.onSurfaceVariant.withOpacity(0.5),
        ),
        const SizedBox(height: 12),
        Text(
          '还没有通知数据',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '点击右上角刷新获取最新通知',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  InputDecoration _decoration(
    BuildContext context,
    String label,
    IconData icon, {
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20),
      suffixIcon: suffix,
      filled: true,
      fillColor: AppTheme.cardColor(context),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppTheme.borderColor(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppTheme.borderColor(context)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }

  String _formatTime(DateTime time) {
    final String hour = time.hour.toString().padLeft(2, '0');
    final String minute = time.minute.toString().padLeft(2, '0');
    return '${time.month}月${time.day}日 $hour:$minute';
  }

  String _formatDuration(Duration duration) {
    final int minutes = duration.inMinutes;
    final int seconds = duration.inSeconds % 60;
    if (minutes > 0) return '$minutes:${seconds.toString().padLeft(2, '0')}';
    return '0:${seconds.toString().padLeft(2, '0')}';
  }
}

class _NoticeTile extends StatelessWidget {
  const _NoticeTile({required this.notice});

  final XxtNotice notice;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: AppTheme.cardColor(context),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showDetail(context),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderColor(context)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  color: notice.isRead
                      ? theme.colorScheme.outlineVariant
                      : theme.colorScheme.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      notice.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 13.5,
                        fontWeight:
                            notice.isRead ? FontWeight.w400 : FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      <String>[
                        if (notice.sender.isNotEmpty) notice.sender,
                        if (notice.publishTime.isNotEmpty) notice.publishTime,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant.withOpacity(0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetail(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: SizedBox(
              height: MediaQuery.of(sheetContext).size.height * 0.6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    notice.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    <String>[
                      if (notice.sender.isNotEmpty) notice.sender,
                      if (notice.publishTime.isNotEmpty) notice.publishTime,
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Divider(height: 22),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Text(
                        notice.content.isEmpty ? '（无正文）' : notice.content,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.7,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
