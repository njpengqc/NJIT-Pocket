import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 与 NexioSchedule 兼容的课程条目。
class Course {
  const Course({
    required this.name,
    required this.teacher,
    required this.classroom,
    required this.dayOfWeek,
    required this.startSection,
    required this.endSection,
    required this.weeks,
    required this.color,
    this.skipWeeks = const <int>{},
  });

  final String name;
  final String teacher;
  final String classroom;
  final int dayOfWeek; // 1=周一
  final int startSection;
  final int endSection;
  final List<int> weeks;
  final int color; // ARGB
  final Set<int> skipWeeks;

  bool isActive(int week) =>
      !skipWeeks.contains(week) && (weeks.isEmpty || weeks.contains(week));

  Course copyWith({
    String? name,
    String? teacher,
    String? classroom,
    int? dayOfWeek,
    int? startSection,
    int? endSection,
    List<int>? weeks,
    int? color,
    Set<int>? skipWeeks,
  }) {
    return Course(
      name: name ?? this.name,
      teacher: teacher ?? this.teacher,
      classroom: classroom ?? this.classroom,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      startSection: startSection ?? this.startSection,
      endSection: endSection ?? this.endSection,
      weeks: weeks ?? this.weeks,
      color: color ?? this.color,
      skipWeeks: skipWeeks ?? this.skipWeeks,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'teacher': teacher,
        'classroom': classroom,
        'dayOfWeek': dayOfWeek,
        'startSection': startSection,
        'endSection': endSection,
        'weeks': weeks,
        'color': color,
        'skipWeeks': skipWeeks.toList(),
      };

  factory Course.fromJson(Map<String, dynamic> json) {
    return Course(
      name: (json['name'] ?? '').toString(),
      teacher: (json['teacher'] ?? '').toString(),
      classroom: (json['classroom'] ?? '').toString(),
      dayOfWeek: (json['dayOfWeek'] as num?)?.toInt() ?? 1,
      startSection: (json['startSection'] as num?)?.toInt() ?? 1,
      endSection: (json['endSection'] as num?)?.toInt() ?? 1,
      weeks: (json['weeks'] as List<dynamic>?)
              ?.map((dynamic e) => (e as num).toInt())
              .toList() ??
          <int>[],
      color: (json['color'] as num?)?.toInt() ?? 0xFF4CAF50,
      skipWeeks: (json['skipWeeks'] as List<dynamic>?)
              ?.map((dynamic e) => (e as num).toInt())
              .toSet() ??
          <int>{},
    );
  }
}

class TimetableData {
  const TimetableData({
    required this.courses,
    required this.startDate,
    required this.totalWeeks,
  });

  final List<Course> courses;
  final DateTime? startDate;
  final int totalWeeks;

  bool get isEmpty => courses.isEmpty;

  int get currentWeek {
    final DateTime? start = startDate;
    if (start == null) return 1;
    final DateTime monday = DateTime(start.year, start.month, start.day);
    final int days = DateTime.now().difference(monday).inDays;
    if (days < 0) return 1;
    final int week = days ~/ 7 + 1;
    return week.clamp(1, totalWeeks);
  }

  /// 默认展示的周次：如果今天是周末，且本周没有周末课程，
  /// 就直接展示下一周，避免周末打开课表只看到空表。
  int get defaultWeek {
    final int week = currentWeek;
    final DateTime now = DateTime.now();
    if (now.weekday < DateTime.saturday) return week;
    if (week >= totalWeeks) return week;
    final bool hasWeekend = coursesForWeek(week)
        .any((Course course) => course.dayOfWeek >= DateTime.saturday);
    return hasWeekend ? week : week + 1;
  }

  List<Course> coursesForWeek(int week) =>
      courses.where((Course course) => course.isActive(week)).toList();

  Map<String, dynamic> toJson() => <String, dynamic>{
        'courses': courses.map((Course c) => c.toJson()).toList(),
        'startDate': startDate?.toIso8601String(),
        'totalWeeks': totalWeeks,
      };

  factory TimetableData.fromJson(Map<String, dynamic> json) {
    return TimetableData(
      courses: (json['courses'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((Map e) => Course.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          <Course>[],
      startDate: DateTime.tryParse((json['startDate'] ?? '').toString()),
      totalWeeks: (json['totalWeeks'] as num?)?.toInt() ?? 20,
    );
  }
}

/// 课表存取与 NexioSchedule JSON 导入。
class TimetableService {
  TimetableService._();

  static final TimetableService instance = TimetableService._();

  static const String _key = 'timetable_v1';

  /// 估算当前学期的开学第一周周一。
  ///
  /// 教务接口不返回学期开始日期；不设置时 currentWeek 永远是第 1 周。
  /// 秋季学期按 9 月第一个周一、春季学期按 2 月 18 日后的第一个周一估算。
  static DateTime semesterStart(DateTime now) {
    DateTime firstMonday(int year, int month, int day) {
      final DateTime date = DateTime(year, month, day);
      final int offset = (DateTime.monday - date.weekday + 7) % 7;
      return date.add(Duration(days: offset));
    }

    if (now.month >= 8) return firstMonday(now.year, 9, 1);
    if (now.month == 1) return firstMonday(now.year - 1, 9, 1);
    return firstMonday(now.year, 2, 18);
  }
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

  Future<TimetableData?> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return null;
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return TimetableData.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(TimetableData data) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(data.toJson()));
  }

  Future<void> clear() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  /// 支持 NexioSchedule 备份 JSON，以及「拾光」的 config + courses 格式。
  /// 返回导入的课程数量；失败时抛出带说明的异常。
  Future<int> importJson(String text) async {
    final dynamic decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const FormatException('不是有效的课表 JSON');
    }
    final Map<String, dynamic> root = decoded.cast<String, dynamic>();
    final dynamic rawCourses = root['courses'] ?? root['data']?['courses'];
    if (rawCourses is! List || rawCourses.isEmpty) {
      throw const FormatException('未找到课程数据');
    }

    final Map<String, dynamic>? settings = _firstMap(<dynamic>[
      root['semester_settings'],
      root['settings'],
      root['config'],
      root['data']?['semester_settings'],
      root['data']?['config'],
    ]);

    DateTime? startDate;
    final dynamic startRaw = settings?['class_start_time'] ??
        settings?['semesterStartDate'] ??
        settings?['startDate'];
    if (startRaw != null) {
      startDate = DateTime.tryParse(
        startRaw.toString().replaceAll('/', '-'),
      );
    }

    final int totalWeeks = (settings?['total_weeks'] as num?)?.toInt() ??
        (settings?['semesterTotalWeeks'] as num?)?.toInt() ??
        20;

    final List<Course> courses = <Course>[];
    for (final dynamic raw in rawCourses) {
      if (raw is! Map) continue;
      final Map<String, dynamic> item = raw.cast<String, dynamic>();
      final String name = (item['name'] ?? '').toString().trim();
      if (name.isEmpty) continue;

      final int day = (item['dayOfWeek'] as num?)?.toInt() ??
          (item['day'] as num?)?.toInt() ??
          1;
      final int start =
          (item['startSection'] as num?)?.toInt() ?? 1;
      final int end =
          (item['endSection'] as num?)?.toInt() ?? start;
      final int startSection = start.clamp(1, 11).toInt();
      final int endSection = end.clamp(startSection, 11).toInt();

      List<int> weeks = <int>[];
      final dynamic selected = item['selectedWeeks'] ?? item['weeks'];
      if (selected is List) {
        weeks = selected
            .whereType<num>()
            .map((num e) => e.toInt())
            .toList();
      }
      if (weeks.isEmpty) {
        final int startWeek = (item['startWeek'] as num?)?.toInt() ?? 1;
        final int endWeek = (item['endWeek'] as num?)?.toInt() ?? totalWeeks;
        final int weekType = (item['weekType'] as num?)?.toInt() ?? 0;
        for (int w = startWeek; w <= endWeek; w++) {
          if (weekType == 1 && w.isEven) continue;
          if (weekType == 2 && w.isOdd) continue;
          weeks.add(w);
        }
      }

      int color = (item['colorRes'] as num?)?.toInt() ??
          (item['color'] as num?)?.toInt() ??
          _palette[name.hashCode.abs() % _palette.length];
      color = color & 0xFFFFFFFF;

      courses.add(
        Course(
          name: name,
          teacher: (item['teacher'] ?? '').toString(),
          classroom:
              (item['classroom'] ?? item['position'] ?? '').toString(),
          dayOfWeek: day.clamp(1, 7).toInt(),
          startSection: startSection,
          endSection: endSection,
          weeks: weeks,
          color: color,
        ),
      );
    }

    if (courses.isEmpty) {
      throw const FormatException('没有可导入的课程');
    }

    await save(
      TimetableData(
        courses: courses,
        startDate: startDate,
        totalWeeks: totalWeeks.clamp(1, 30),
      ),
    );
    return courses.length;
  }

  Map<String, dynamic>? _firstMap(List<dynamic> values) {
    for (final dynamic value in values) {
      if (value is Map) return value.cast<String, dynamic>();
    }
    return null;
  }
}
