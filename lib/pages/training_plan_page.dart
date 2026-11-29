import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/auth_controller.dart';
import '../state/jwgl_controller.dart';
import '../state/network_controller.dart';
import '../theme/app_theme.dart';
import 'login_page.dart';
import 'jwgl_login_page.dart';

class TrainingPlanPage extends StatefulWidget {
  const TrainingPlanPage({super.key});

  @override
  State<TrainingPlanPage> createState() => _TrainingPlanPageState();
}

class _TrainingPlanPageState extends State<TrainingPlanPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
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
    await context.read<JwglController>().loadTrainingPlan(
          onCampus: context.read<NetworkController>().onCampus,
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
    await context.read<JwglController>().loadTrainingPlan(onCampus: onCampus);
  }

  @override
  Widget build(BuildContext context) {
    final JwglController jwgl = context.watch<JwglController>();
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '培养方案',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新',
            onPressed: jwgl.loadingTraining ? null : _load,
            icon: jwgl.loadingTraining
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
      ),
      body: jwgl.loadingTraining && jwgl.trainingPlan == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : jwgl.trainingPlan == null
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(28, 80, 28, 24),
                  children: <Widget>[
                    const Icon(Icons.description_outlined, size: 42),
                    const SizedBox(height: 12),
                    Text(
                      jwgl.trainingError ?? '暂未获取到培养方案',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: _load,
                      child: const Text('重新获取'),
                    ),
                    if (jwgl.trainingError?.contains('教务登录') == true)
                      TextButton.icon(
                        onPressed: _openJwglLogin,
                        icon: const Icon(Icons.login_rounded, size: 17),
                        label: const Text('登录教务系统'),
                      ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
                  children: <Widget>[
                    if (jwgl.trainingError != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          jwgl.trainingError!,
                          style: const TextStyle(fontSize: 11, height: 1.5),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.cardColor(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.borderColor(context)),
                      ),
                      child: SelectableText(
                        jwgl.trainingPlan!,
                        style: const TextStyle(fontSize: 12, height: 1.7),
                      ),
                    ),
                  ],
                ),
    );
  }
}
