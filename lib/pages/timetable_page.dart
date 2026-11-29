import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/file_service.dart';
import '../services/jwgl_service.dart';
import '../services/timetable_service.dart';
import '../services/wakeup_service.dart';
import '../state/auth_controller.dart';
import '../state/network_controller.dart';
import '../theme/app_theme.dart';
import 'login_page.dart';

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

  Future<void> _importFromJwgl() async {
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
                '正在从教务系统读取课表，请稍候…',
                style: TextStyle(fontSize: 12, height: 1.5),
              ),
            ),
          ],
        ),
      ),
    );

    try {
      final List<JwglTimetableCourse> source =
          await JwglService.instance.fetchTimetable(
        onCampus: context.read<NetworkController>().onCampus,
      );
      const List<int> palette = <int>[
        0xFF4CAF50,
        0xFF2196F3,
        0xFFFF9800,
        0xFFF44336,
        0xFFE6B422,
        0xFFE91E63,
        0xFF00BCD4,
        0xFF3F51B5,
        0xFFAB47BC,
        0xFF009688,
        0xFF673AB7,
      ];
      final List<Course> courses = <Course>[];
      int totalWeeks = _data?.totalWeeks ?? 20;
      for (final JwglTimetableCourse item in source) {
        for (final int week in item.weeks) {
          if (week > totalWeeks) totalWeeks = week;
        }
        courses.add(
          Course(
            name: item.name,
            teacher: item.teacher,
            classroom: item.classroom,
            dayOfWeek: item.day.clamp(1, 7).toInt(),
            startSection: item.startSection.clamp(1, 11).toInt(),
            endSection: item.endSection.clamp(1, 11).toInt(),
            weeks: item.weeks,
            color: palette[item.name.hashCode.abs() % palette.length],
          ),
        );
      }
      await TimetableService.instance.save(
        TimetableData(
          courses: courses,
          startDate: _data?.startDate ??
              TimetableService.semesterStart(DateTime.now()),
          totalWeeks: totalWeeks,
        ),
      );
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已从教务导入 ${courses.length} 门课程')),
      );
    } catch (error) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('教务课表导入失败：$error')),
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

  Future<void> _addCourse() async {
    final TimetableData? data = _data;
    final int totalWeeks = data?.totalWeeks ?? 20;
    final Course? course = await showDialog<Course>(
      context: context,
      builder: (_) => _CourseEditorDialog(
        totalWeeks: totalWeeks,
        initial: null,
        forcedWeek: null,
      ),
    );
    if (course == null || !mounted) return;
    final List<Course> courses = <Course>[
      ...?data?.courses,
      course,
    ];
    await TimetableService.instance.save(
      TimetableData(
        courses: courses,
        startDate: data?.startDate,
        totalWeeks: totalWeeks,
      ),
    );
    await _load();
  }

  Future<void> _editCourse(Course course, {bool temporary = false}) async {
    final TimetableData? data = _data;
    if (data == null) return;
    final Course? draft = await showDialog<Course>(
      context: context,
      builder: (_) => _CourseEditorDialog(
        totalWeeks: data.totalWeeks,
        initial: course,
        forcedWeek: temporary ? _week : null,
      ),
    );
    if (draft == null || !mounted) return;

    final List<Course> courses = List<Course>.from(data.courses);
    final int index = courses.indexOf(course);
    if (index < 0) return;

    if (temporary) {
      courses[index] = course.copyWith(
        skipWeeks: <int>{...course.skipWeeks, _week},
      );
      courses.add(
        draft.copyWith(
          weeks: <int>[_week],
          skipWeeks: <int>{},
        ),
      );
    } else {
      courses[index] = draft.copyWith(skipWeeks: course.skipWeeks);
    }

    await TimetableService.instance.save(
      TimetableData(
        courses: courses,
        startDate: data.startDate,
        totalWeeks: data.totalWeeks,
      ),
    );
    await _load();
  }

  Future<void> _skipThisWeek(Course course) async {
    final TimetableData? data = _data;
    if (data == null) return;
    final List<Course> courses = List<Course>.from(data.courses);
    final int index = courses.indexOf(course);
    if (index < 0) return;
    courses[index] = course.copyWith(
      skipWeeks: <int>{...course.skipWeeks, _week},
    );
    await TimetableService.instance.save(
      TimetableData(
        courses: courses,
        startDate: data.startDate,
        totalWeeks: data.totalWeeks,
      ),
    );
    await _load();
  }

  Future<void> _deleteCourse(Course course) async {
    final TimetableData? data = _data;
    if (data == null) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('删除这门课程？'),
        content: Text('${course.name} 将从本地课表中移除。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final List<Course> courses = List<Course>.from(data.courses)
      ..remove(course);
    await TimetableService.instance.save(
      TimetableData(
        courses: courses,
        startDate: data.startDate,
        totalWeeks: data.totalWeeks,
      ),
    );
    await _load();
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
          IconButton(
            tooltip: '添加课程',
            onPressed: _addCourse,
            icon: const Icon(Icons.add_rounded, size: 22),
          ),
          PopupMenuButton<String>(
            tooltip: '导入课表',
            icon: const Icon(Icons.upload_file_rounded, size: 21),
            onSelected: (String value) {
              if (value == 'wakeup') {
                _importWakeUp();
              } else if (value == 'jwgl') {
                _importFromJwgl();
              } else {
                _import();
              }
            },
            itemBuilder: (BuildContext context) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'jwgl',
                child: Text('从教务系统导入'),
              ),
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
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: _addCourse,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('手动添加课程'),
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
    final bool showWeekend = courses.any((Course course) => course.dayOfWeek >= 6);
    final int dayCount = showWeekend ? 7 : 5;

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
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              const double timeWidth = 40;
              const double horizontalPadding = 8;
              final double available =
                  constraints.maxWidth - timeWidth - horizontalPadding * 2;
              final double dayWidth = available / dayCount;
              final bool compact = dayCount == 7;

              return GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragEnd: (DragEndDetails details) {
                  final double velocity = details.primaryVelocity ?? 0;
                  if (velocity < -250 && _week < totalWeeks) {
                    setState(() => _week++);
                  } else if (velocity > 250 && _week > 1) {
                    setState(() => _week--);
                  }
                },
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    horizontalPadding,
                    0,
                    horizontalPadding,
                    20,
                  ),
                  child: Column(
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: AppTheme.cardColor(context),
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: AppTheme.borderColor(context)),
                        ),
                        child: Row(
                          children: <Widget>[
                            const SizedBox(width: timeWidth),
                            for (int day = 1; day <= dayCount; day++)
                              SizedBox(
                                width: dayWidth,
                                child: Text(
                                  _dayNames[day - 1],
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: compact ? 10.5 : 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      _buildGrid(
                        courses,
                        dayCount: dayCount,
                        dayWidth: dayWidth,
                        timeWidth: timeWidth,
                        compact: compact,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildGrid(
    List<Course> courses, {
    required int dayCount,
    required double dayWidth,
    required double timeWidth,
    required bool compact,
  }) {
    const double rowHeight = 68;
    final ThemeData theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: timeWidth,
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
                          fontSize: compact ? 10 : 11.5,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _sectionTimes[i].split('-').first,
                        style: TextStyle(
                          fontSize: compact ? 7.5 : 8.5,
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
        for (int day = 1; day <= dayCount; day++)
          SizedBox(
            width: dayWidth,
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
                    left: 1,
                    right: 1,
                    height: (course.endSection - course.startSection + 1) *
                            rowHeight -
                        3,
                    child: _CourseBlock(
                      course: course,
                      compact: compact,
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
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _editCourse(course);
                      },
                      icon: const Icon(Icons.edit_rounded, size: 16),
                      label: const Text('编辑'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _editCourse(course, temporary: true);
                      },
                      icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                      label: const Text('仅本周调整'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _skipThisWeek(course);
                      },
                      child: const Text('本周停课'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _deleteCourse(course);
                      },
                      child: Text(
                        '删除',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ],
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

class _CourseEditorDialog extends StatefulWidget {
  const _CourseEditorDialog({
    required this.totalWeeks,
    required this.initial,
    required this.forcedWeek,
  });

  final int totalWeeks;
  final Course? initial;
  final int? forcedWeek;

  @override
  State<_CourseEditorDialog> createState() => _CourseEditorDialogState();
}

class _CourseEditorDialogState extends State<_CourseEditorDialog> {
  static const List<int> _palette = <int>[
    0xFF4CAF50,
    0xFF2196F3,
    0xFFFF9800,
    0xFFF44336,
    0xFFE6B422,
    0xFFE91E63,
    0xFF00BCD4,
    0xFF3F51B5,
    0xFFAB47BC,
    0xFF009688,
    0xFF673AB7,
  ];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _teacher;
  late final TextEditingController _classroom;
  late final TextEditingController _weeks;
  late int _day;
  late int _start;
  late int _end;

  @override
  void initState() {
    super.initState();
    final Course? initial = widget.initial;
    _name = TextEditingController(text: initial?.name ?? '');
    _teacher = TextEditingController(text: initial?.teacher ?? '');
    _classroom = TextEditingController(text: initial?.classroom ?? '');
    _weeks = TextEditingController(
      text: widget.forcedWeek != null
          ? '${widget.forcedWeek}'
          : (initial == null || initial.weeks.isEmpty
              ? '1-${widget.totalWeeks}'
              : _formatWeeks(initial.weeks)),
    );
    _day = initial?.dayOfWeek ?? 1;
    _start = initial?.startSection ?? 1;
    _end = initial?.endSection ?? _start;
  }

  @override
  void dispose() {
    _name.dispose();
    _teacher.dispose();
    _classroom.dispose();
    _weeks.dispose();
    super.dispose();
  }

  List<int> _parseWeeks(String raw) {
    final Set<int> result = <int>{};
    for (String token in raw.split(RegExp(r'[,，、\s]+'))) {
      token = token.trim();
      if (token.isEmpty) continue;
      if (token.contains('-')) {
        final List<String> parts = token.split('-');
        final int? a = int.tryParse(parts.first);
        final int? b = int.tryParse(parts.last);
        if (a != null && b != null) {
          for (int i = a; i <= b; i++) {
            if (i >= 1 && i <= widget.totalWeeks) result.add(i);
          }
        }
      } else {
        final int? value = int.tryParse(token);
        if (value != null && value >= 1 && value <= widget.totalWeeks) {
          result.add(value);
        }
      }
    }
    return result.toList()..sort();
  }

  String _formatWeeks(List<int> weeks) {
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
    return parts.join(',');
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final List<int> weeks = widget.forcedWeek != null
        ? <int>[widget.forcedWeek!]
        : _parseWeeks(_weeks.text);
    if (weeks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写有效的周次，例如 1-16')),
      );
      return;
    }
    final int start = _start;
    final int end = _end < start ? start : _end;
    final Course? initial = widget.initial;
    final int color = initial?.color ??
        _palette[_name.text.trim().hashCode.abs() % _palette.length];
    Navigator.of(context).pop(
      Course(
        name: _name.text.trim(),
        teacher: _teacher.text.trim(),
        classroom: _classroom.text.trim(),
        dayOfWeek: _day,
        startSection: start,
        endSection: end,
        weeks: weeks,
        color: color,
        skipWeeks: initial?.skipWeeks ?? const <int>{},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool temporary = widget.forcedWeek != null;
    return AlertDialog(
      title: Text(
        temporary
            ? '调整第 ${widget.forcedWeek} 周'
            : (widget.initial == null ? '添加课程' : '编辑课程'),
      ),
      content: SizedBox(
        width: 430,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: '课程名称',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  validator: (String? value) =>
                      (value == null || value.trim().isEmpty)
                          ? '请输入课程名称'
                          : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextFormField(
                        controller: _teacher,
                        decoration: const InputDecoration(
                          labelText: '教师',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _classroom,
                        decoration: const InputDecoration(
                          labelText: '上课地点',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _day,
                        decoration: const InputDecoration(
                          labelText: '星期',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: <DropdownMenuItem<int>>[
                          for (int i = 1; i <= 7; i++)
                            DropdownMenuItem<int>(
                              value: i,
                              child: Text('周${_weekLabel(i)}'),
                            ),
                        ],
                        onChanged: (int? value) =>
                            setState(() => _day = value ?? 1),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _start,
                        decoration: const InputDecoration(
                          labelText: '开始节',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: <DropdownMenuItem<int>>[
                          for (int i = 1; i <= 11; i++)
                            DropdownMenuItem<int>(
                              value: i,
                              child: Text('第 $i 节'),
                            ),
                        ],
                        onChanged: (int? value) =>
                            setState(() => _start = value ?? 1),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _end,
                        decoration: const InputDecoration(
                          labelText: '结束节',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: <DropdownMenuItem<int>>[
                          for (int i = 1; i <= 11; i++)
                            DropdownMenuItem<int>(
                              value: i,
                              child: Text('第 $i 节'),
                            ),
                        ],
                        onChanged: (int? value) =>
                            setState(() => _end = value ?? _start),
                      ),
                    ),
                  ],
                ),
                if (!temporary) ...<Widget>[
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _weeks,
                    decoration: const InputDecoration(
                      labelText: '周次',
                      hintText: '例如 1-16，或 1,3,5,7',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ] else ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    '只会调整第 ${widget.forcedWeek} 周，其他周保持不变。',
                    style: const TextStyle(fontSize: 11.5, height: 1.5),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }

  String _weekLabel(int day) {
    const List<String> labels = <String>[
      '一',
      '二',
      '三',
      '四',
      '五',
      '六',
      '日',
    ];
    return labels[day - 1];
  }
}
class _CourseBlock extends StatelessWidget {
  const _CourseBlock({
    required this.course,
    required this.compact,
    required this.onTap,
  });

  final Course course;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = Color(course.color);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: color.withOpacity(0.16),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withOpacity(0.45), width: 0.8),
        ),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool tight = constraints.maxHeight < 90;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  course.name,
                  maxLines: tight ? 2 : 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 8.5 : 10.5,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
                if (course.classroom.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    course.classroom,
                    maxLines: tight ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 7 : 8.5,
                      height: 1.25,
                      color: color.withOpacity(0.9),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
