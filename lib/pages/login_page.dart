import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/sites.dart';
import '../models/site.dart';
import '../services/credential_store.dart';
import '../services/portal_service.dart';
import '../state/auth_controller.dart';
import '../state/jwgl_controller.dart';
import '../state/network_controller.dart';
import '../theme/app_theme.dart';
import 'web_page.dart';

/// 原生登录页：输入学号 / 密码（必要时加验证码），由 App 在后台把凭据
/// 填进学校统一身份认证页面并提交。密码可保存到系统安全存储，下次自动登录。
class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    this.intranet = false,
    this.autoSubmit = false,
  });

  /// true 时登录校内信息门户，false 时登录校外门户。
  final bool intranet;

  /// 已保存账号密码时是否自动提交（用于进入依赖校内门户的服务）。
  final bool autoSubmit;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _userController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _captchaController = TextEditingController();

  late final AuthController _auth;
  bool _busy = false;
  bool _loadingCreds = true;
  bool _obscure = true;
  bool _remember = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthController>();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final SavedCredential? saved = await CredentialStore.read();
    if (!mounted) return;
    setState(() {
      if (saved != null) {
        _userController.text = saved.username;
        _passwordController.text = saved.password;
        _remember = true;
        if (widget.autoSubmit) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_busy) _submit();
          });
        }
      } else {
        _userController.text = _auth.username ?? '';
      }
      _loadingCreds = false;
    });
  }

  @override
  void dispose() {
    if (!_auth.isLoggedIn) {
      _auth.cancelLogin();
    }
    _userController.dispose();
    _passwordController.dispose();
    _captchaController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _auth.isBusy) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final String captcha = _captchaController.text.trim();
    if (_auth.captchaImage != null && captcha.isEmpty) {
      setState(() => _error = '请输入验证码');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });

    final PortalLoginOutcome outcome = await _auth.login(
      _userController.text.trim(),
      _passwordController.text,
      captcha: captcha.isEmpty ? null : captcha,
      remember: _remember,
      intranet: widget.intranet,
    );
    if (!mounted) return;
    setState(() => _busy = false);

    switch (outcome) {
      case PortalLoginOutcome.success:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('登录成功')),
        );
        context.read<JwglController>().autoRefresh(
              onCampus: context.read<NetworkController>().onCampus,
            );
        Navigator.of(context).pop(true);
        break;
      case PortalLoginOutcome.needCaptcha:
        _captchaController.clear();
        setState(() => _error = _auth.message ?? '请输入验证码');
        break;
      case PortalLoginOutcome.needManual:
        await _showWebFallback(_auth.message ?? '需要在网页中完成验证');
        break;
      case PortalLoginOutcome.failed:
        setState(() => _error = _auth.message ?? '登录失败，请稍后重试');
        break;
    }
  }

  Future<void> _refreshCaptcha() async {
    setState(() => _error = null);
    final bool ok = await _auth.refreshCaptcha() != null;
    if (!mounted) return;
    if (!ok) {
      setState(() => _error = '验证码刷新失败，可以改用网页登录');
    }
  }

  Future<void> _showWebFallback(String reason) async {
    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('需要在学校页面继续'),
        content: Text(
          '$reason\n\n可以改用 App 内的网页登录完成这一步，登录后其余页面都不再需要网页。',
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

    setState(() => _busy = true);
    final bool ok = await _auth.checkSession();
    if (!mounted) return;
    setState(() => _busy = false);

    if (ok) {
      if (_remember) {
        await _auth.saveCredential(
          _userController.text.trim(),
          _passwordController.text,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = '仍未检测到登录状态，请确认已完成登录后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AuthController auth = context.watch<AuthController>();
    final bool busy = _busy || auth.isBusy;
    final bool hasCaptcha = auth.captchaImage != null;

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
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: AppTheme.headerGradient,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.person_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '学校统一身份认证',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '登录后门户、教务等入口都会复用这次登录',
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
            if (_loadingCreds)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: LinearProgressIndicator(minHeight: 2),
              ),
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
            if (hasCaptcha) ...<Widget>[
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _captchaController,
                      keyboardType: TextInputType.text,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: _decoration(
                        context,
                        '验证码',
                        Icons.verified_outlined,
                      ),
                      onSubmitted: (_) => _submit(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    children: <Widget>[
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: busy ? null : _refreshCaptcha,
                        child: Container(
                          width: 108,
                          height: 50,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppTheme.borderColor(context),
                            ),
                          ),
                          child: Image.memory(
                            auth.captchaImage!,
                            width: 100,
                            height: 42,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '点击刷新',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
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
                    '记住密码（保存在系统安全存储，下次自动登录）',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 6),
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
            const SizedBox(height: 18),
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
                    : Text(hasCaptcha ? '提交验证码并登录' : '登录'),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: busy ? null : _openWebLogin,
              child: const Text('使用应用内网页登录'),
            ),
            const SizedBox(height: 10),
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
                      '密码只会填入学校统一身份认证页面，App 不会上传到其他服务器。'
                      '不勾选「记住密码」时，密码只用于本次登录。',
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
