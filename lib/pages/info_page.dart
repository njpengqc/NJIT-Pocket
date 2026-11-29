import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/xxt_item.dart';
import '../services/jwgl_service.dart';
import '../services/weather_service.dart';
import '../state/auth_controller.dart';
import '../state/chaoxing_controller.dart';
import '../state/jwgl_controller.dart';
import '../state/network_controller.dart';
import '../state/weather_controller.dart';
import '../theme/app_theme.dart';
import 'login_page.dart';
import 'notice_page.dart';

/// 信息页：天气与学习通动态，不再重复「入口」里的服务卡片。
class InfoPage extends StatelessWidget {
  const InfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final WeatherController weather = context.watch<WeatherController>();
    final WeatherData? data = weather.data;
    final ChaoxingController xxt = context.watch<ChaoxingController>();
    final JwglController jwgl = context.watch<JwglController>();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '信息',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新全部信息',
            onPressed: () {
              context.read<WeatherController>().load(force: true);
              if (xxt.isLoggedIn) {
                xxt.refresh();
              }
              if (context.read<AuthController>().isLoggedIn) {
                jwgl.loadExams(
                  onCampus: context.read<NetworkController>().onCampus,
                  force: true,
                );
              }
            },
            icon: const Icon(Icons.refresh_rounded, size: 21),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await context.read<WeatherController>().load(force: true);
          if (xxt.isLoggedIn) await xxt.refresh();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
          children: <Widget>[
            _WeatherPanel(data: data, weather: weather),
            const SizedBox(height: 22),
            Row(
              children: <Widget>[
                Text(
                  '学习通动态',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NoticePage(),
                    ),
                  ),
                  child: const Text('查看全部', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
            if (!xxt.isLoggedIn)
              _EmptyInfoCard(
                icon: Icons.lock_outline_rounded,
                text: '学习通未登录，登录后可查看作业、考试与通知。',
                actionLabel: '去登录',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const NoticePage()),
                ),
              )
            else if (xxt.priorityItems.isEmpty)
              _EmptyInfoCard(
                icon: Icons.inbox_rounded,
                text: '暂无缓存动态，打开学习通手动刷新。',
                actionLabel: '打开学习通',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const NoticePage()),
                ),
              )
            else
              for (final XxtItem item in xxt.priorityItems.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _InfoItem(
                    item: item,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const NoticePage(),
                      ),
                    ),
                  ),
                ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Text(
                  '考试安排',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: jwgl.loadingExams
                      ? null
                      : () => _loadExams(context, jwgl),
                  icon: jwgl.loadingExams
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 15),
                  label: const Text('刷新', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
            if (jwgl.examError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  jwgl.examError!,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            if (jwgl.exams.isEmpty)
              _EmptyInfoCard(
                icon: Icons.event_available_rounded,
                text: jwgl.loadingExams
                    ? '正在从教务获取考试安排…'
                    : '暂无考试信息，点击从教务获取。',
                actionLabel: '获取',
                onTap: () => _loadExams(context, jwgl),
              )
            else
              for (final ExamInfo exam in jwgl.exams.take(5))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ExamCard(exam: exam),
                ),
            const SizedBox(height: 16),
            Text(
              '更多信息聚合将在后续版本加入。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _loadExams(
  BuildContext context,
  JwglController jwgl,
) async {
  final AuthController auth = context.read<AuthController>();
  if (!auth.isLoggedIn) {
    final bool? ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const LoginPage()),
    );
    if (!context.mounted || ok != true) return;
  }
  await jwgl.loadExams(
    onCampus: context.read<NetworkController>().onCampus,
    force: true,
  );
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({required this.exam});

  final ExamInfo exam;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 4,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFFDC2626),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  exam.course,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  <String>[
                    if (exam.timeText.isNotEmpty) exam.timeText,
                    if (exam.location.isNotEmpty) exam.location,
                    if (exam.seat.isNotEmpty) '座号 ${exam.seat}',
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    height: 1.45,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeatherPanel extends StatelessWidget {
  const _WeatherPanel({required this.data, required this.weather});

  final WeatherData? data;
  final WeatherController weather;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[
            theme.colorScheme.primary,
            theme.colorScheme.primary.withOpacity(0.7),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: data == null
          ? Row(
              children: <Widget>[
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    weather.loading
                        ? '正在获取天气…'
                        : (weather.error ?? '天气暂时不可用'),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                if (!weather.loading)
                  TextButton(
                    onPressed: () =>
                        context.read<WeatherController>().load(force: true),
                    child: const Text(
                      '重试',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${data!.temperature.round()}°',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 46,
                        fontWeight: FontWeight.w300,
                        height: 1,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            data!.description,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '体感 ${data!.feelsLike.round()}° · ${data!.city}',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.75),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (data!.alerts.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.13),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (final String alert in data!.alerts)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 14,
                                  color: Color(0xFFFFE082),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    alert,
                                    style: const TextStyle(
                                      color: Color(0xFFFFF8E1),
                                      fontSize: 10.5,
                                      height: 1.45,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _EmptyInfoCard extends StatelessWidget {
  const _EmptyInfoCard({
    required this.icon,
    required this.text,
    required this.actionLabel,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final String actionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                height: 1.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: onTap,
            child: Text(actionLabel, style: const TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

class _InfoItem extends StatelessWidget {
  const _InfoItem({required this.item, required this.onTap});

  final XxtItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: AppTheme.cardColor(context),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderColor(context)),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 4,
                height: 28,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      <String>[
                        item.kind.label,
                        if (item.source.isNotEmpty) item.source,
                        if (item.deadline != null) item.deadlineText,
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
