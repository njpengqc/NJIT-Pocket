import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/file_service.dart';
import '../services/timetable_service.dart';
import '../services/wakeup_service.dart';
import '../theme/app_theme.dart';

/// 课表：兼容 NexioSchedule 导出的 JSON，本地保存并支持周次切换。
class TimetablePage extends StatefulWidget {
  const TimetablePage({super.key});

  @override
  State<TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<TimetablePage> {
  static const List<String> _dayNames = <String>[
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ];

  static const List<String> _sectionTimes = <String>[
    '08:00-08:45',
    '08:55-09:40',
    '10:10-10:55',
    '11:05-11:50',
    '13:40-14:25',
    '14:35-15:20',
    '15:40-16:25',
    '16:35-17:20',
    '18:30-19:15',
    '19:25-20:10',
    '20:20-21:05',
  ];

  TimetableData? _data;
  bool _loading = true;
  int _week = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final TimetableData? data = await TimetableService.instance.load();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
      _week = data?.currentWeek ?? 1;
    });
  }

  Future<void> _import() async {
    final TextEditingController controller = TextEditingController();
    final String? text = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('导入课表'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  '在 NexioSchedule 中导出 JSON 后粘贴到这里。',
                  style: TextStyle(fontSize: 11.5, height: 1.5),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: controller,
                  maxLines: 9,
                  style: const TextStyle(fontSize: 11, height: 1.4),
                  decoration: const InputDecoration(
                    hintText: '{ "courses": [ ... ] }',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () async {
                final String? file = await FileService.pickJsonFile();
                if (file != null && file.isNotEmpty) {
                  controller.text = file;
                }
              },
              child: const Text('从文件'),
            ),
            TextButton(
              onPressed: () async {
                final ClipboardData? clipboard =
                    await Clipboard.getData(Clipboard.kTextPlain);
                if (clipboard?.text != null) {
                  controller.text = clipboard!.text!;
                }
              },
              child: const Text('粘贴'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text),
              child: const Text('导入'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (text == null || text.trim().isEmpty || !mounted) return;

    try {
      final int count = await TimetableService.instance.importJson(text);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已导入 $count 门课程')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导入失败：$error')),
      );
    }
  }

  Future<void> _importWakeUp() async {
    final TextEditingController controller = TextEditingController();
    final String? text = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('导入 WakeUp 课表'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                '粘贴 WakeUp 分享的整段口令文本，App 会自动提取口令并解析。',
                style: TextStyle(fontSize: 11.5, height: 1.5),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                maxLines: 4,
                style: const TextStyle(fontSize: 12, height: 1.4),
                decoration: const InputDecoration(
                  hintText: '例如：你的分享口令为 xxxxxxxx',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () async {
              final ClipboardData? clipboard =
                  await Clipboard.getData(Clipboard.kTextPlain);
              if (clipboard?.text != null) controller.text = clipboard!.text!;
            },
            child: const Text('粘贴'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (text == null || text.trim().isEmpty || !mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: <Widget>[
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 14),
            Expanded(
              child: Text(
                '正在连接 WakeUp 并解析课表，请稍候…',
                style: TextStyle(fontSize: 12, height: 1.5),
              ),
            ),
          ],
        ),
      ),
    );

    try {
      final int count = await WakeUpService.instance.import(text);
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已从 WakeUp 导入 $count 门课程')),
      );
    } catch (error) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('WakeUp 导入失败：$error')),
      );
    }
  }

  Future<void> _clear() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('清空课表？'),
        content: const Text('仅删除本机保存的课表，不影响 NexioSchedule 中的数据。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await TimetableService.instance.clear();
    if (!mounted) return;
    setState(() => _data = null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '课表',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        actions: <Widget>[
          PopupMenuButton<String>(
            tooltip: '导入课表',
            icon: const Icon(Icons.upload_file_rounded, size: 21),
            onSelected: (String value) {
              if (value == 'wakeup') {
                _importWakeUp();
              } else {
                _import();
              }
            },
            itemBuilder: (BuildContext context) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'json',
                child: Text('导入 NexioSchedule JSON'),
              ),
              PopupMenuItem<String>(
                value: 'wakeup',
                child: Text('导入 WakeUp 口令'),
              ),
            ],
          ),
          if (_data != null)
            IconButton(
              tooltip: '清空课表',
              onPressed: _clear,
              icon: const Icon(Icons.delete_outline_rounded, size: 21),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _data == null || _data!.isEmpty
              ? _buildEmpty()
              : _buildTable(_data!),
    );
  }

  Widget _buildEmpty() {
    final ThemeData theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 30, 20, 32),
      children: <Widget>[
        Icon(
          Icons.calendar_month_rounded,
          size: 52,
          color: theme.colorScheme.primary.withOpacity(0.7),
        ),
        const SizedBox(height: 14),
        Text(
          '还没有课表',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '支持导入 NexioSchedule 导出的 JSON 课表，数据只保存在本机。',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            height: 1.6,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _import,
          icon: const Icon(Icons.file_open_rounded, size: 18),
          label: const Text('导入 NexioSchedule 课表'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _importWakeUp,
          icon: const Icon(Icons.sync_rounded, size: 18),
          label: const Text('从 WakeUp 口令导入'),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.cardColor(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderColor(context)),
          ),
          child: Text(
            '导出方法：在 NexioSchedule 中进入「数据与备份」→ 导出 / 分享课表 → 复制 JSON，'
            '回到这里粘贴导入。',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              height: 1.6,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTable(TimetableData data) {
    final ThemeData theme = Theme.of(context);
    final List<Course> courses = data.coursesForWeek(_week);
    final int totalWeeks = data.totalWeeks;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: <Widget>[
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: _week > 1 ? () => setState(() => _week--) : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 22),
              ),
              Text(
                '第 $_week 周',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                ' / $totalWeeks',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed:
                    _week < totalWeeks ? () => setState(() => _week++) : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 22),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() => _week = data.currentWeek),
                child: const Text(
                  '本周',
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: 46 + _dayNames.length * 64,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
                child: Column(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: AppTheme.cardColor(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.borderColor(context)),
                      ),
                      child: Row(
                        children: <Widget>[
                          const SizedBox(width: 46),
                          for (final String day in _dayNames)
                            SizedBox(
                              width: 64,
                              child: Text(
                                day,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    _buildGrid(courses),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGrid(List<Course> courses) {
    const double rowHeight = 68;
    final ThemeData theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 46,
          child: Column(
            children: <Widget>[
              for (int i = 0; i < _sectionTimes.length; i++)
                SizedBox(
                  height: rowHeight,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _sectionTimes[i].split('-').first,
                        style: TextStyle(
                          fontSize: 8,
                          color: theme.colorScheme.onSurfaceVariant
                              .withOpacity(0.75),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        for (int day = 1; day <= 7; day++)
          SizedBox(
            width: 64,
            height: rowHeight * _sectionTimes.length,
            child: Stack(
                children: <Widget>[
                  for (int i = 0; i < _sectionTimes.length; i++)
                    Positioned(
                      top: i * rowHeight,
                      left: 0,
                      right: 0,
                      height: rowHeight,
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: AppTheme.borderColor(context),
                              width: 0.6,
                            ),
                          ),
                        ),
                      ),
                    ),
                  for (final Course course in courses
                      .where((Course c) => c.dayOfWeek == day))
                    Positioned(
                      top: (course.startSection - 1) * rowHeight + 1,
                      left: 2,
                      right: 2,
                      height: (course.endSection - course.startSection + 1) *
                              rowHeight -
                          3,
                      child: _CourseBlock(
                        course: course,
                        onTap: () => _showCourse(course),
                      ),
                    ),
                ],
              ),
            ),
      ],
    );
  }

  void _showCourse(Course course) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  course.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                _detailRow(theme, '时间',
                    '周${_dayNames[course.dayOfWeek - 1]} '
                    '第 ${course.startSection}-${course.endSection} 节'),
                if (course.classroom.isNotEmpty)
                  _detailRow(theme, '地点', course.classroom),
                if (course.teacher.isNotEmpty)
                  _detailRow(theme, '教师', course.teacher),
                _detailRow(
                  theme,
                  '周次',
                  course.weeks.isEmpty
                      ? '每周'
                      : _compressWeeks(course.weeks),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(ThemeData theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 42,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  String _compressWeeks(List<int> weeks) {
    final List<int> sorted = List<int>.from(weeks)..sort();
    final List<String> parts = <String>[];
    int start = sorted.first;
    int previous = start;
    for (int i = 1; i < sorted.length; i++) {
      if (sorted[i] == previous + 1) {
        previous = sorted[i];
        continue;
      }
      parts.add(start == previous ? '$start' : '$start-$previous');
      start = previous = sorted[i];
    }
    parts.add(start == previous ? '$start' : '$start-$previous');
    return '${parts.join('、')} 周';
  }
}

class _CourseBlock extends StatelessWidget {
  const _CourseBlock({required this.course, required this.onTap});

  final Course course;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = Color(course.color);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: color.withOpacity(0.16),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: color.withOpacity(0.45), width: 0.8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              course.name,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                height: 1.28,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
            if (course.classroom.isNotEmpty &&
                course.endSection > course.startSection)
              Text(
                course.classroom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 8,
                  height: 1.3,
                  color: color.withOpacity(0.85),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
