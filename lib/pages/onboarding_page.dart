import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/credential_store.dart';
import '../services/location_service.dart';
import '../services/portal_service.dart';
import '../state/auth_controller.dart';
import '../state/network_controller.dart';
import '../theme/app_theme.dart';
import 'login_page.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _controller = PageController();
  final TextEditingController _user = TextEditingController();
  final TextEditingController _password = TextEditingController();
  int _page = 0;
  bool _obscure = true;
  bool _remember = true;
  bool _busy = false;
  bool _locationRequested = false;
  bool _locationGranted = false;
  String? _loginMessage;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final SavedCredential? saved = await CredentialStore.read();
    if (!mounted || saved == null) return;
    setState(() {
      _user.text = saved.username;
      _password.text = saved.password;
      _remember = true;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    if (page < 0 || page > 3) return;
    _controller.animateToPage(
      page,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
    );
  }

  Future<void> _finish() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_done_v1', true);
    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onFinished();
  }

  Future<void> _login() async {
    if (_busy) return;
    final String username = _user.text.trim();
    final String password = _password.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _loginMessage = '请输入信息门户账号和密码');
      return;
    }

    setState(() {
      _busy = true;
      _loginMessage = null;
    });
    final AuthController auth = context.read<AuthController>();
    final bool intranet = context.read<NetworkController>().onCampus;
    final PortalLoginOutcome outcome = await auth.login(
      username,
      password,
      remember: _remember,
      intranet: intranet,
    );
    if (!mounted) return;
    setState(() => _busy = false);

    if (outcome == PortalLoginOutcome.success) {
      _goTo(2);
      return;
    }

    if (outcome == PortalLoginOutcome.needCaptcha ||
        outcome == PortalLoginOutcome.needManual) {
      await CredentialStore.save(username, password);
      if (!mounted) return;
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => LoginPage(intranet: intranet),
        ),
      );
      if (!mounted) return;
      if (auth.isLoggedIn) {
        _goTo(2);
      } else {
        setState(() => _loginMessage = auth.message ?? '登录未完成，请重试');
      }
      return;
    }

    setState(() {
      _loginMessage = auth.message ?? '登录失败，请检查账号密码';
    });
  }

  Future<void> _requestLocation() async {
    final bool granted = await LocationService.requestPermission();
    if (!mounted) return;
    setState(() {
      _locationRequested = true;
      _locationGranted = granted;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AuthController auth = context.watch<AuthController>();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: PageView(
                controller: _controller,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (int index) => setState(() => _page = index),
                children: <Widget>[
                  _welcomePage(),
                  _loginPage(auth),
                  _locationPage(),
                  _finishPage(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (int i = 0; i < 4; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: i == _page ? 20 : 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: i == _page
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant
                                .withOpacity(0.25),
                        borderRadius: BorderRadius.circular(4),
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

  Widget _pageScaffold({
    required IconData icon,
    required String title,
    required String description,
    required List<Widget> children,
    String? step,
  }) {
    final ThemeData theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(26, 26, 26, 24),
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Icon(icon, size: 28, color: theme.colorScheme.primary),
            ),
            const Spacer(),
            if (step != null)
              Text(
                step,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        const SizedBox(height: 22),
        Text(
          title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          description,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            height: 1.65,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 22),
        ...children,
      ],
    );
  }

  Widget _welcomePage() {
    return _pageScaffold(
      icon: Icons.school_rounded,
      title: '欢迎使用 NJIT Pocket',
      description: '南京工程学院的一站式校园入口。接下来用三步完成初始化，之后打开就能直接使用。',
      step: '1 / 4',
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.cardColor(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderColor(context)),
          ),
          child: const Column(
            children: <Widget>[
              _FeatureRow(icon: Icons.login_rounded, text: '登录信息门户，共享教务登录态'),
              SizedBox(height: 10),
              _FeatureRow(icon: Icons.my_location_rounded, text: '授权定位，显示当前位置天气'),
              SizedBox(height: 10),
              _FeatureRow(icon: Icons.lock_outline_rounded, text: '凭据只保存在本机，不上传第三方'),
            ],
          ),
        ),
        const SizedBox(height: 22),
        FilledButton(
          onPressed: () => _goTo(1),
          child: const Text('开始设置'),
        ),
        TextButton(
          onPressed: _finish,
          child: const Text('跳过初始化'),
        ),
      ],
    );
  }

  Widget _loginPage(AuthController auth) {
    return _pageScaffold(
      icon: Icons.account_circle_rounded,
      title: '登录信息门户',
      description: '登录一次后，教务、考试、课表与学籍信息都会使用同一登录态。也可以稍后登录。',
      step: '2 / 4',
      children: <Widget>[
        if (auth.isLoggedIn)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF16A34A).withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: <Widget>[
                Icon(Icons.check_circle_rounded, size: 18, color: Color(0xFF16A34A)),
                SizedBox(width: 8),
                Text('信息门户已登录', style: TextStyle(fontSize: 12)),
              ],
            ),
          )
        else ...<Widget>[
          TextField(
            controller: _user,
            keyboardType: TextInputType.text,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: '学号 / 账号',
              prefixIcon: Icon(Icons.person_outline_rounded),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: _obscure,
            decoration: InputDecoration(
              labelText: '密码',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              '记住账号密码（Android Keystore 加密）',
              style: TextStyle(fontSize: 11.5),
            ),
            value: _remember,
            onChanged: (bool? value) =>
                setState(() => _remember = value ?? false),
          ),
          if (_loginMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _loginMessage!,
                style: const TextStyle(fontSize: 11, color: Color(0xFFB91C1C)),
              ),
            ),
          FilledButton(
            onPressed: _busy ? null : _login,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('登录信息门户'),
          ),
          TextButton(
            onPressed: () => _goTo(2),
            child: const Text('稍后登录'),
          ),
        ],
        if (auth.isLoggedIn)
          FilledButton(
            onPressed: () => _goTo(2),
            child: const Text('下一步'),
          ),
      ],
    );
  }

  Widget _locationPage() {
    return _pageScaffold(
      icon: Icons.my_location_rounded,
      title: '开启定位',
      description: '授权后会显示当前位置的实时天气。拒绝也没关系，将使用南京工程学院江宁校区作为默认位置。',
      step: '3 / 4',
      children: <Widget>[
        FilledButton.icon(
          onPressed: _locationRequested ? null : _requestLocation,
          icon: Icon(
            _locationGranted
                ? Icons.check_circle_rounded
                : Icons.location_on_outlined,
          ),
          label: Text(
            _locationGranted
                ? '已授权定位'
                : (_locationRequested ? '未授权，使用默认位置' : '允许定位'),
          ),
        ),
        TextButton(
          onPressed: () => _goTo(3),
          child: const Text('使用默认位置，继续'),
        ),
      ],
    );
  }

  Widget _finishPage() {
    return _pageScaffold(
      icon: Icons.auto_awesome_rounded,
      title: '一切就绪',
      description: '愿你的每一节课都不迟到，每一次考试都顺利，每一份作业都按时完成。',
      step: '4 / 4',
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.cardColor(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderColor(context)),
          ),
          child: const Text(
            '之后可以在「我的」里修改登录、网络、主题与缓存设置。',
            style: TextStyle(fontSize: 11.5, height: 1.6),
          ),
        ),
        const SizedBox(height: 22),
        FilledButton(
          onPressed: _finish,
          child: const Text('进入 NJIT Pocket'),
        ),
      ],
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 11.5, height: 1.4)),
        ),
      ],
    );
  }
}
