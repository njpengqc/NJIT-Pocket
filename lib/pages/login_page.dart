import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/sites.dart';
import '../models/site.dart';
import '../services/portal_service.dart';
import '../state/auth_controller.dart';
import '../theme/app_theme.dart';
import 'web_page.dart';

/// 原生登录页：输入学号 / 密码后，由 App 在后台把这些信息填进学校
/// 统一身份认证页面并提交，登录态落在共享的 Cookie 里。
/// 遇到验证码等无法自动完成的情况，会引导到应用内网页登录。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _userController;
  final TextEditingController _passwordController = TextEditingController();

  bool _submitting = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _userController = TextEditingController(
      text: context.read<AuthController>().username ?? '',
    );
  }

  @override
  void dispose() {
    _userController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _submitting = true;
      _error = null;
    });

    final AuthController auth = context.read<AuthController>();
    final PortalLoginOutcome outcome = await auth.login(
      _userController.text.trim(),
      _passwordController.text,
    );
    if (!mounted) return;
    setState(() => _submitting = false);

    switch (outcome) {
      case PortalLoginOutcome.success:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('登录成功')),
        );
        Navigator.of(context).pop(true);
        break;
      case PortalLoginOutcome.needCaptcha:
      case PortalLoginOutcome.needManual:
        await _showWebFallback(auth.message ?? '需要在网页中完成验证');
        break;
      case PortalLoginOutcome.failed:
        setState(() => _error = auth.message ?? '登录失败，请稍后重试');
        break;
    }
  }

  Future<void> _showWebFallback(String reason) async {
    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('需要在学校页面继续'),
        content: Text(
          '$reason\n\n学校登录页可能要求输入验证码或确认安全提示，'
          '这一步可以在 App 内的网页登录里完成，登录后其余页面都不再需要网页。',
          style: const TextStyle(height: 1.5),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('稍后'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('去登录'),
          ),
        ],
      ),
    );
    if (go == true && mounted) await _openWebLogin();
  }

  Future<void> _openWebLogin() async {
    final AuthController auth = context.read<AuthController>();
    final Site portal = Sites.byId('ehall')!;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WebPage(
          site: portal,
          overrideUrl: PortalService.portalUrl,
        ),
      ),
    );
    if (!mounted) return;

    setState(() => _submitting = true);
    final bool ok = await auth.checkSession();
    if (!mounted) return;
    setState(() => _submitting = false);

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('登录成功')),
      );
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = '仍未检测到登录状态，请确认已完成登录后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AuthController auth = context.watch<AuthController>();
    final bool busy = _submitting || auth.isBusy;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '登录信息门户',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          children: <Widget>[
            const SizedBox(height: 12),
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                gradient: AppTheme.headerGradient,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.person_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '使用学校统一身份认证登录',
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '登录后，信息门户、教务系统等入口都会复用这次登录状态。'
              '账号密码只用于登录，App 不会保存密码。',
              style: theme.textTheme.bodySmall?.copyWith(
                height: 1.6,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 26),
            TextFormField(
              controller: _userController,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const <String>[AutofillHints.username],
              decoration: _decoration(context, '学号 / 工号', Icons.badge_outlined),
              validator: (String? value) {
                if (value == null || value.trim().isEmpty) return '请输入学号';
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              autofillHints: const <String>[AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              decoration: _decoration(
                context,
                '密码',
                Icons.lock_outline_rounded,
                suffix: IconButton(
                  tooltip: _obscure ? '显示密码' : '隐藏密码',
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 19,
                  ),
                ),
              ),
              validator: (String? value) {
                if (value == null || value.isEmpty) return '请输入密码';
                return null;
              },
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.error.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.error_outline_rounded,
                      size: 16,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            SizedBox(
              height: 46,
              child: FilledButton(
                onPressed: busy ? null : _submit,
                child: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('登录'),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: busy ? null : _openWebLogin,
              child: const Text('使用应用内网页登录'),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.cardColor(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.borderColor(context)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '首次登录可能需要输入验证码。遇到这种情况会引导你在'
                      '应用内网页完成一次登录，之后仍可继续使用原生入口。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        height: 1.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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
}
