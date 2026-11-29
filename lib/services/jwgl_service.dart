import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'headless_web.dart';
import 'portal_service.dart';

class JwglException implements Exception {
  JwglException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ExamInfo {
  const ExamInfo({
    required this.course,
    required this.timeText,
    required this.start,
    required this.end,
    required this.location,
    required this.campus,
    required this.seat,
    required this.examName,
  });

  final String course;
  final String timeText;
  final DateTime? start;
  final DateTime? end;
  final String location;
  final String campus;
  final String seat;
  final String examName;

  bool get upcoming => end == null || end!.isAfter(DateTime.now());

  Map<String, dynamic> toJson() => <String, dynamic>{
        'course': course,
        'time': timeText,
        'start': start?.toIso8601String(),
        'end': end?.toIso8601String(),
        'location': location,
        'campus': campus,
        'seat': seat,
        'examName': examName,
      };

  factory ExamInfo.fromJson(Map<String, dynamic> json) {
    return ExamInfo(
      course: (json['course'] ?? '').toString(),
      timeText: (json['time'] ?? '').toString(),
      start: DateTime.tryParse((json['start'] ?? '').toString()),
      end: DateTime.tryParse((json['end'] ?? '').toString()),
      location: (json['location'] ?? '').toString(),
      campus: (json['campus'] ?? '').toString(),
      seat: (json['seat'] ?? '').toString(),
      examName: (json['examName'] ?? '').toString(),
    );
  }
}

class StudentProfile {
  const StudentProfile({
    required this.name,
    required this.studentId,
    required this.college,
    required this.major,
    required this.className,
    required this.grade,
  });

  final String name;
  final String studentId;
  final String college;
  final String major;
  final String className;
  final String grade;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'studentId': studentId,
        'college': college,
        'major': major,
        'className': className,
        'grade': grade,
      };

  factory StudentProfile.fromJson(Map<String, dynamic> json) {
    return StudentProfile(
      name: (json['name'] ?? '').toString(),
      studentId: (json['studentId'] ?? '').toString(),
      college: (json['college'] ?? '').toString(),
      major: (json['major'] ?? '').toString(),
      className: (json['className'] ?? '').toString(),
      grade: (json['grade'] ?? '').toString(),
    );
  }
}

class JwglTimetableCourse {
  const JwglTimetableCourse({
    required this.name,
    required this.teacher,
    required this.classroom,
    required this.day,
    required this.startSection,
    required this.endSection,
    required this.weeks,
  });

  final String name;
  final String teacher;
  final String classroom;
  final int day;
  final int startSection;
  final int endSection;
  final List<int> weeks;
}

class JwglService {
  JwglService._();

  static final JwglService instance = JwglService._();

  static const String _baseKey = 'jwgl_webvpn_base_v1';
  static const String examPath =
      '/jwglxt/kwgl/kscx_cxXsksxxIndex.html?gnmkdm=N358105&layout=default';
  static const String profilePath =
      '/jwglxt/xsxxxggl/xsgrxxwh_cxXsgrxx.html?gnmkdm=N100801&layout=default';
  static const String timetablePath =
      '/jwglxt/kbcx/xskbcx_cxXskbcxIndex.html?gnmkdm=N2151&layout=default';
  static const String timetableAltPath =
      '/jwglxt/kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151&layout=default';

  static const String _examJs = '''
(function(){
  var rows = Array.prototype.slice.call(document.querySelectorAll('#tabGrid tr[role="row"]'));
  var out = [];
  rows.forEach(function(row){
    var item = {};
    row.querySelectorAll('td[aria-describedby^="tabGrid_"]').forEach(function(td){
      var key = td.getAttribute('aria-describedby').replace('tabGrid_', '');
      item[key] = (td.innerText || '').replace(/\\s+/g, ' ').trim();
    });
    if (item.kcmc) out.push(item);
  });
  return JSON.stringify(out);
})();
''';

  static const String _profileJs = '''
(function(){
  function text(el){ return el ? (el.innerText || '').trim() : ''; }
  function byLabel(label){
    var labels = Array.prototype.slice.call(document.querySelectorAll('label'));
    for (var i = 0; i < labels.length; i++) {
      var value = (labels[i].innerText || '').replace(/\\s/g, '');
      if (value.indexOf(label) === 0) {
        var parent = labels[i].parentElement;
        var p = parent ? parent.querySelector('.form-control-static') : null;
        return text(p);
      }
    }
    return '';
  }
  function byId(id){
    var el = document.querySelector('#' + id + ' .form-control-static');
    return text(el);
  }
  return JSON.stringify({
    name: byLabel('姓名'),
    studentId: byLabel('学号'),
    college: byId('col_jg_id'),
    major: byId('col_zyh_id'),
    className: byId('col_bh_id'),
    grade: byId('col_njdm_id')
  });
})();
''';

  static const String _trainingTabJs = '''
(function(){
  var tab = document.querySelector('a[href="#content_xsxxgl_pyfaxx"]');
  if (tab) tab.click();
})();
''';

  static const String _trainingJs = '''
(function(){
  var el = document.querySelector('#content_xsxxgl_pyfaxx');
  return JSON.stringify({
    text: el ? (el.innerText || '').replace(/\\n{3,}/g, '\\n\\n').trim() : ''
  });
})();
''';

  static const String _termJs = '''
(function(){
  var now = new Date();
  var year = now.getFullYear();
  var month = now.getMonth() + 1;
  var start = month >= 8 ? year : year - 1;
  var term = (month >= 8 || month === 1) ? '3' : '12';
  var academic = start + '-' + (start + 1);
  function setSelect(selector, matcher){
    var el = document.querySelector(selector);
    if (!el || !el.options) return false;
    for (var i = 0; i < el.options.length; i++) {
      var text = (el.options[i].text || '').trim();
      var value = (el.options[i].value || '').trim();
      if (matcher(text, value)) {
        el.value = value;
        el.dispatchEvent(new Event('change', { bubbles: true }));
        return true;
      }
    }
    return false;
  }
  setSelect('#xnm', function(text, value){
    return text.indexOf(academic) >= 0 || text.indexOf(String(start)) >= 0;
  });
  setSelect('#xqm', function(text, value){
    if (value === term) return true;
    if (term === '3') return text === '1' || text.indexOf('第一') >= 0 || text.indexOf('秋') >= 0;
    return text === '2' || text.indexOf('第二') >= 0 || text.indexOf('春') >= 0;
  });
  var button = document.querySelector('#search_btn, #btn_cx, button[name="search"], #btn_search');
  if (button) button.click();
})();
''';

  static const String _timetableJs = '''(function(){
  var out = [];
  document.querySelectorAll('#kblist_table tbody[id^="xq_"]').forEach(function(tbody){
    var day = parseInt(tbody.id.substring(3), 10);
    if (!day || day < 1 || day > 7) return;
    tbody.querySelectorAll('td[id^="jc_"]').forEach(function(td){
      var match = td.id.match(/^jc_\\d+-(\\d+)-(\\d+)\$/);
      if (!match) return;
      var start = parseInt(match[1], 10);
      var end = parseInt(match[2], 10);
      td.querySelectorAll('.timetable_con').forEach(function(div){
        var titleEl = div.querySelector('u.title');
        var name = titleEl ? (titleEl.innerText || '').trim() : '';
        if (!name) return;
        var text = (div.innerText || '').replace(/\\s+/g, ' ');
        function pick(re){
          var m = text.match(re);
          return m ? m[1].trim() : '';
        }
        var weeksText = pick(/周数[:：]\\s*([0-9,，\\-]+)\\s*周/);
        if (!weeksText) weeksText = pick(/\\((\\d+-\\d+)节\\)/);
        out.push({
          name: name,
          teacher: pick(/教师\\s*[:：]\\s*(.*?)(?:\\s+教学班|\\s+\$)/),
          classroom: pick(/上课地点[:：]\\s*(.*?)(?:\\s+教师|\\s+教学班|\\s+\$)/),
          day: day,
          start: start,
          end: end,
          weeks: weeksText
        });
      });
    });
  });
  return JSON.stringify(out);
})();
''';

  Future<String> _baseUrl({required bool onCampus}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? cached = prefs.getString(_baseKey);
    if (cached != null && cached.isNotEmpty) return cached;

    // 先通过信息门户「教务系统新」建立教务登录态，再取回 WebVPN 地址。
    // 直接打开教务登录页会要求滑块验证，门户应用入口通常已完成单点登录。
    final String? appUrl = await PortalService.instance.launchApp(
      PortalService.jwglAppId,
      intranet: onCampus,
    );
    if (appUrl != null && appUrl.isNotEmpty) {
      final int index = appUrl.indexOf('/jwglxt');
      final String base =
          index >= 0 ? appUrl.substring(0, index) : appUrl;
      await prefs.setString(_baseKey, base);
      return base;
    }

    if (onCampus) return 'http://jwjxnew.njit.edu.cn';
    throw JwglException('无法进入教务系统，请确认信息门户登录状态');
  }

  Future<String?> _extract({
    required String path,
    required String script,
    required bool onCampus,
    String? preScript,
  }) async {
    final String base = await _baseUrl(onCampus: onCampus);
    final String url = '$base$path';
    final String? raw = await runHeadlessPage<String>(
      url: url,
      timeout: const Duration(seconds: 55),
      action: (InAppWebViewController controller) async {
        if (preScript != null) {
          await controller.evaluateJavascript(source: preScript);
          await Future<void>.delayed(const Duration(milliseconds: 1800));
        }
        for (int i = 0; i < 10; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 700));
          final dynamic result =
              await controller.evaluateJavascript(source: script);
          if (result is String && result.isNotEmpty) return result;
        }
        return null;
      },
    );
    if (raw == null || raw.isEmpty) {
      throw JwglException('未能读取教务页面，登录可能已过期');
    }
    return raw;
  }

  Future<List<ExamInfo>> fetchExams({required bool onCampus}) async {
    final String? raw = await _extract(
      path: examPath,
      script: _examJs,
      onCampus: onCampus,
    );
    final dynamic decoded = jsonDecode(raw!);
    if (decoded is! List) throw JwglException('考试数据格式异常');
    final DateTime now = DateTime.now();
    final List<ExamInfo> exams = <ExamInfo>[];
    for (final dynamic rawItem in decoded) {
      if (rawItem is! Map) continue;
      final Map<String, dynamic> item = rawItem.cast<String, dynamic>();
      final String course = (item['kcmc'] ?? '').toString();
      if (course.isEmpty) continue;
      final String timeText = (item['kssj'] ?? '').toString();
      final ({DateTime? start, DateTime? end}) range =
          _parseExamTime(timeText);
      if (range.end != null && range.end!.isBefore(now)) continue;
      exams.add(
        ExamInfo(
          course: course,
          timeText: timeText,
          start: range.start,
          end: range.end,
          location: (item['cdmc'] ?? '').toString(),
          campus: (item['cdxqmc'] ?? item['xqmc'] ?? '').toString(),
          seat: (item['zwh'] ?? '').toString(),
          examName: (item['ksmc'] ?? '').toString(),
        ),
      );
    }
    exams.sort((ExamInfo a, ExamInfo b) {
      final DateTime? x = a.start;
      final DateTime? y = b.start;
      if (x == null && y == null) return 0;
      if (x == null) return 1;
      if (y == null) return -1;
      return x.compareTo(y);
    });
    return exams;
  }

  Future<StudentProfile> fetchProfile({required bool onCampus}) async {
    final String? raw = await _extract(
      path: profilePath,
      script: _profileJs,
      onCampus: onCampus,
    );
    final dynamic decoded = jsonDecode(raw!);
    if (decoded is! Map) throw JwglException('个人信息格式异常');
    final StudentProfile profile = StudentProfile.fromJson(
      decoded.cast<String, dynamic>(),
    );
    if (profile.name.isEmpty && profile.studentId.isEmpty) {
      throw JwglException('未读取到个人信息，请确认已登录信息门户');
    }
    return profile;
  }

  Future<String> fetchTrainingPlan({required bool onCampus}) async {
    final String? raw = await _extract(
      path: profilePath,
      script: _trainingJs,
      onCampus: onCampus,
      preScript: _trainingTabJs,
    );
    final dynamic decoded = jsonDecode(raw!);
    if (decoded is! Map) throw JwglException('培养方案格式异常');
    final String text = (decoded['text'] ?? '').toString().trim();
    if (text.isEmpty) {
      throw JwglException('未读取到培养方案内容');
    }
    return text;
  }

  Future<List<JwglTimetableCourse>> fetchTimetable({
    required bool onCampus,
  }) async {
    String? lastError;
    for (final String path in <String>[timetablePath, timetableAltPath]) {
      try {
        final String? raw = await _extract(
          path: path,
          script: _timetableJs,
          onCampus: onCampus,
          preScript: _termJs,
        );
        final dynamic decoded = jsonDecode(raw!);
        if (decoded is! List) continue;
        final List<JwglTimetableCourse> courses =
            _parseTimetableCourses(decoded);
        if (courses.isNotEmpty) return courses;
      } catch (error) {
        lastError = error.toString();
      }
    }
    throw JwglException(lastError ?? '教务课表为空，可能还没有选课数据');
  }

  List<JwglTimetableCourse> _parseTimetableCourses(List<dynamic> decoded) {
    final List<JwglTimetableCourse> courses = <JwglTimetableCourse>[];
    for (final dynamic rawItem in decoded) {
      if (rawItem is! Map) continue;
      final Map<String, dynamic> item = rawItem.cast<String, dynamic>();
      final String name = (item['name'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      courses.add(
        JwglTimetableCourse(
          name: name,
          teacher: (item['teacher'] ?? '').toString(),
          classroom: (item['classroom'] ?? '').toString(),
          day: (item['day'] as num?)?.toInt() ?? 1,
          startSection: (item['start'] as num?)?.toInt() ?? 1,
          endSection: (item['end'] as num?)?.toInt() ?? 1,
          weeks: _parseWeeks((item['weeks'] ?? '').toString()),
        ),
      );
    }
    return courses;
  }

  ({DateTime? start, DateTime? end}) _parseExamTime(String text) {
    final RegExpMatch? match = RegExp(
      r'(\d{4})-(\d{1,2})-(\d{1,2})\s*[（(]?\s*(\d{1,2}):(\d{2})\s*[-~至]\s*(\d{1,2}):(\d{2})',
    ).firstMatch(text);
    if (match == null) {
      return (start: null, end: null);
    }
    try {
      final DateTime start = DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
        int.parse(match.group(4)!),
        int.parse(match.group(5)!),
      );
      DateTime end = DateTime(
        start.year,
        start.month,
        start.day,
        int.parse(match.group(6)!),
        int.parse(match.group(7)!),
      );
      if (end.isBefore(start)) end = end.add(const Duration(days: 1));
      return (start: start, end: end);
    } catch (_) {
      return (start: null, end: null);
    }
  }

  List<int> _parseWeeks(String raw) {
    final Set<int> weeks = <int>{};
    for (String token in raw.split(RegExp(r'[,，、\s]+'))) {
      token = token.trim();
      if (token.isEmpty) continue;
      if (token.contains('-')) {
        final List<String> parts = token.split('-');
        final int? a = int.tryParse(parts.first);
        final int? b = int.tryParse(parts.last);
        if (a != null && b != null) {
          for (int i = a; i <= b; i++) {
            weeks.add(i);
          }
        }
      } else {
        final int? value = int.tryParse(token);
        if (value != null) weeks.add(value);
      }
    }
    return weeks.toList()..sort();
  }

  Future<void> clearBaseCache() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_baseKey);
  }
}
