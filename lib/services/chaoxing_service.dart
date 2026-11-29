import 'dart:convert';
import 'dart:io';

import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/xxt_item.dart';

class ChaoxingException implements Exception {
  ChaoxingException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _HttpResult {
  const _HttpResult(this.status, this.body);

  final int status;
  final String body;
}

class _Course {
  const _Course({
    required this.name,
    required this.courseId,
    required this.classId,
    required this.cpi,
  });

  final String name;
  final String courseId;
  final String classId;
  final String cpi;
}

class _WorkEntry {
  const _WorkEntry({
    required this.title,
    required this.status,
    required this.url,
  });

  final String title;
  final String status;
  final String url;
}

/// 学习通（超星）只读客户端：登录、通知、作业、考试。
/// 协议来自开源项目 xxt-assistant 的公开结论，仅用于读取自己的数据。
class ChaoxingService {
  ChaoxingService._();

  static final ChaoxingService instance = ChaoxingService._();

  static const String _aesKey = 'u2oh6Vu^HWe4_AES';
  static const String _cookieKey = 'xxt_cookies_v1';
  static const String _ua =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  static const Set<String> _doneMarks = <String>{
    '已完成',
    '已提交',
    '待批阅',
    '已批阅',
    '已批改',
    '已交卷',
    '已评分',
    '已互评',
  };

  final Map<String, String> _cookies = <String, String>{};
  bool _cookiesLoaded = false;

  Future<void> _loadCookies() async {
    if (_cookiesLoaded) return;
    _cookiesLoaded = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_cookieKey);
      if (raw == null || raw.isEmpty) return;
      final dynamic decoded = jsonDecode(raw);
      if (decoded is Map) {
        decoded.forEach((dynamic key, dynamic value) {
          _cookies[key.toString()] = value.toString();
        });
      }
    } catch (_) {
      // ignore
    }
  }

  Future<void> _saveCookies() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cookieKey, jsonEncode(_cookies));
    } catch (_) {
      // ignore
    }
  }

  Future<void> clearSession() async {
    _cookies.clear();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cookieKey);
    } catch (_) {
      // ignore
    }
  }

  String _encryptText(String text) {
    final encrypt.Key key = encrypt.Key.fromUtf8(_aesKey);
    final encrypt.IV iv = encrypt.IV.fromUtf8(_aesKey);
    final encrypt.Encrypter encrypter = encrypt.Encrypter(
      encrypt.AES(key, mode: encrypt.AESMode.cbc),
    );
    return encrypter.encrypt(text, iv: iv).base64;
  }

  void _captureCookies(HttpClientResponse response) {
    final List<String>? headers = response.headers[HttpHeaders.setCookieHeader];
    if (headers == null) return;
    for (final String header in headers) {
      for (final String part in header.split(',')) {
        final String first = part.split(';').first.trim();
        final int index = first.indexOf('=');
        if (index <= 0) continue;
        final String name = first.substring(0, index).trim();
        final String value = first.substring(index + 1).trim();
        if (name.isNotEmpty && RegExp(r'^[A-Za-z0-9_\-]+$').hasMatch(name)) {
          _cookies[name] = value;
        }
      }
    }
  }

  Future<_HttpResult> _send(
    String method,
    Uri uri, {
    Map<String, String>? form,
    String? referer,
  }) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final HttpClientRequest request =
          method == 'POST' ? await client.postUrl(uri) : await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, _ua);
      request.headers.set(HttpHeaders.acceptLanguageHeader, 'zh-CN,zh;q=0.9');
      request.headers.set(
        HttpHeaders.refererHeader,
        referer ?? 'https://i.chaoxing.com/',
      );
      if (_cookies.isNotEmpty) {
        request.headers.set(
          HttpHeaders.cookieHeader,
          _cookies.entries
              .map((MapEntry<String, String> e) => '${e.key}=${e.value}')
              .join('; '),
        );
      }
      request.followRedirects = true;
      if (form != null) {
        request.headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
          charset: 'utf-8',
        );
        request.write(Uri(queryParameters: form).query);
      }
      final HttpClientResponse response = await request.close();
      _captureCookies(response);
      final String body = await response.transform(utf8.decoder).join();
      return _HttpResult(response.statusCode, body);
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _throttle() =>
      Future<void>.delayed(const Duration(milliseconds: 350));

  Future<String> _get(
    String url, {
    Map<String, String>? params,
    String? referer,
  }) async {
    await _throttle();
    Uri uri = Uri.parse(url);
    if (params != null) uri = uri.replace(queryParameters: params);
    final _HttpResult result = await _send('GET', uri, referer: referer);
    return result.body;
  }

  Future<void> login(String username, String password) async {
    await _loadCookies();
    final _HttpResult result = await _send(
      'POST',
      Uri.parse('https://passport2.chaoxing.com/fanyalogin'),
      referer: 'https://passport2.chaoxing.com/login',
      form: <String, String>{
        'fid': '-1',
        'uname': _encryptText(username),
        'password': _encryptText(password),
        'refer': 'https%3A%2F%2Fi.chaoxing.com',
        't': 'true',
        'forbidotherlogin': '0',
        'validate': '',
        'doubleFactorLogin': '0',
        'independentId': '0',
      },
    );

    Map<String, dynamic> data;
    try {
      final dynamic decoded = jsonDecode(result.body);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      data = decoded;
    } catch (_) {
      throw ChaoxingException('登录响应异常，可能需要验证码或网络异常');
    }
    if (data['status'] != true) {
      throw ChaoxingException(
        (data['msg2'] ?? data['msg'] ?? '账号或密码错误').toString(),
      );
    }
    await _saveCookies();
  }

  /// 汇总作业、考试、通知。
  Future<List<XxtItem>> fetchAll() async {
    final List<XxtItem> items = <XxtItem>[];
    items.addAll(await fetchNotices());
    try {
      items.addAll(await fetchHomework());
    } catch (_) {
      // 作业接口失败不影响通知与考试。
    }
    try {
      items.addAll(await fetchExams());
    } catch (_) {
      // ignore
    }
    return items;
  }

  Future<List<XxtItem>> fetchNotices({int limit = 30}) async {
    await _loadCookies();
    final _HttpResult result = await _send(
      'POST',
      Uri.parse('https://notice.chaoxing.com/pc/notice/getNoticeList'),
      referer: 'https://notice.chaoxing.com/pc/notice/myNotice',
      form: <String, String>{
        'type': '0',
        'notice_type': '0',
        'lastValue': '',
        'sort': '0',
        'folderUUID': '',
        'kw': '',
        'startTime': '',
        'endTime': '',
        'gKw': '',
        'gName': '',
        'year': '',
        'tag': '',
        'fidsCode': '',
        'filterSenderPuids': '',
        'filterTags': '',
      },
    );

    Map<String, dynamic> data;
    try {
      final dynamic decoded = jsonDecode(result.body);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      data = decoded;
    } catch (_) {
      throw ChaoxingException('通知接口返回异常，登录态可能已失效');
    }
    if (data['status'] != true) {
      throw ChaoxingException(
        (data['msg'] ?? '登录态已失效，请重新登录').toString(),
      );
    }

    final List<XxtItem> items = <XxtItem>[];
    final dynamic notices = data['notices'];
    final dynamic list = notices is Map ? notices['list'] : null;
    if (list is List) {
      for (final dynamic raw in list) {
        if (raw is! Map) continue;
        final String title = _plain((raw['title'] ?? '').toString());
        final String content = _plain((raw['content'] ?? '').toString());
        final String id = (raw['id'] ?? raw['noticeId'] ?? '').toString();
        if (id.isEmpty && title.isEmpty) continue;
        items.add(
          XxtItem(
            id: 'notice-${id.isEmpty ? title.hashCode : id}',
            kind: XxtKind.notice,
            title: title.isEmpty ? '(无标题通知)' : title,
            content: content,
            source: (raw['createrName'] ?? '').toString(),
            publishText: (raw['completeTime'] ?? '').toString(),
            deadline: _parseNoticeDeadline(content),
            isRead: raw['isread'] == true,
          ),
        );
      }
    }
    await _saveCookies();
    return items.take(limit).toList(growable: false);
  }

  Future<List<XxtItem>> fetchHomework() async {
    final List<_Course> courses = await _fetchCourses();
    final List<XxtItem> items = <XxtItem>[];
    int detailCount = 0;

    for (final _Course course in courses.take(15)) {
      String middle;
      try {
        middle = await _get(
          'https://mooc1.chaoxing.com/visit/stucoursemiddle',
          params: <String, String>{
            'courseid': course.courseId,
            'clazzid': course.classId,
            'cpi': course.cpi,
            'ismooc2': '1',
            'v': '2',
          },
        );
      } catch (_) {
        continue;
      }

      final String workEnc = _hidden(middle, 'workEnc');
      final String enc = _hidden(middle, 'enc');
      final String openc = _hidden(middle, 'openc');
      if (workEnc.isEmpty) continue;

      String listHtml;
      try {
        listHtml = await _get(
          'https://mooc1.chaoxing.com/mooc2/work/list',
          params: <String, String>{
            'courseId': course.courseId,
            'classId': course.classId,
            'cpi': course.cpi,
            'ut': 's',
            'openc': openc,
            'enc': workEnc,
            't': DateTime.now().millisecondsSinceEpoch.toString(),
            'stuenc': enc,
            'isdisplaytable': '2',
          },
        );
      } catch (_) {
        continue;
      }

      for (final _WorkEntry entry in _parseWorkList(listHtml)) {
        if (_isDone(entry.status)) continue;
        DateTime? deadline;
        if (detailCount < 25 && entry.url.isNotEmpty) {
          detailCount++;
          try {
            final String detail = await _get(entry.url);
            deadline = _parseDeadline(detail);
          } catch (_) {
            deadline = null;
          }
        }
        items.add(
          XxtItem(
            id: 'hw-${course.courseId}-${entry.url.hashCode}',
            kind: XxtKind.homework,
            title: entry.title,
            content: '',
            source: course.name,
            publishText: entry.status,
            deadline: deadline,
          ),
        );
      }
    }
    return items;
  }

  Future<List<XxtItem>> fetchExams() async {
    final String html = await _get(
      'https://mooc1-api.chaoxing.com/exam-ans/exam/test/examcode/examlist',
      referer: 'https://i.chaoxing.com/',
    );
    final List<XxtItem> items = <XxtItem>[];
    final RegExp rowRe = RegExp(
      r'<tr[^>]*class="[^"]*dataTr[^"]*"[^>]*>([\s\S]*?)</tr>',
    );
    for (final RegExpMatch row in rowRe.allMatches(html)) {
      final String block = row.group(1) ?? '';
      final List<String> cells = RegExp(r'<td[^>]*>([\s\S]*?)</td>')
          .allMatches(block)
          .map((RegExpMatch m) => _plain(m.group(1) ?? ''))
          .toList();
      if (cells.length < 8) continue;

      final String name = cells[1];
      final String timeText = cells[2];
      final String answerStatus = cells[5];
      if (_isDone(answerStatus)) continue;

      final DateTime? start = _parseExamStart(timeText);
      final DateTime? end = _parseExamEnd(timeText, start);
      if (end != null && end.isBefore(DateTime.now())) continue;

      items.add(
        XxtItem(
          id: 'exam-${name.hashCode}-${timeText.hashCode}',
          kind: XxtKind.exam,
          title: name.isEmpty ? '未命名考试' : name,
          content: '',
          source: _courseFromExam(name),
          publishText: timeText,
          deadline: end ?? start,
        ),
      );
    }
    return items;
  }

  Future<List<_Course>> _fetchCourses() async {
    String fid = '427';
    try {
      final String base = await _get('https://i.chaoxing.com/base');
      final RegExpMatch? match =
          RegExp(r'"fid"\s*:\s*"?(\d+)"?').firstMatch(base) ??
              RegExp(r"var fid = '(\d+)'").firstMatch(base);
      if (match != null) fid = match.group(1)!;
    } catch (_) {
      // 用默认 fid
    }

    final String html = await _get(
      'https://mooc2-ans.chaoxing.com/mooc2-ans/visit/courselistdata',
      params: <String, String>{
        'courseType': '1',
        'courseFid': fid,
        'courseTeacherid': '0',
        'courseOrderBy': '0',
      },
    );

    final List<_Course> courses = <_Course>[];
    final Set<String> seen = <String>{};
    final RegExp linkRe = RegExp(
      r'stucoursemiddle\?courseid=(\d+)&(?:amp;)?clazzid=(\d+)&(?:amp;)?cpi=(\d+)',
    );
    for (final RegExpMatch match in linkRe.allMatches(html)) {
      final String courseId = match.group(1)!;
      final String classId = match.group(2)!;
      final String cpi = match.group(3)!;
      final String key = '$courseId|$classId';
      if (!seen.add(key)) continue;
      final int segmentEnd = (match.end + 2500) < html.length
          ? match.end + 2500
          : html.length;
      final String segment = html.substring(match.end, segmentEnd);
      final RegExpMatch? nameMatch = RegExp(
        r'course-name[^>]*title="([^"]+)"',
      ).firstMatch(segment);
      courses.add(
        _Course(
          name: nameMatch == null ? '未命名课程' : _unescape(nameMatch.group(1)!),
          courseId: courseId,
          classId: classId,
          cpi: cpi,
        ),
      );
    }
    return courses;
  }

  List<_WorkEntry> _parseWorkList(String html) {
    final List<_WorkEntry> entries = <_WorkEntry>[];
    final RegExp liRe = RegExp(r'<li\b([^>]*)>([\s\S]*?)</li>');
    for (final RegExpMatch match in liRe.allMatches(html)) {
      final String attrs = match.group(1) ?? '';
      if (!attrs.contains('goTask') || !attrs.contains('data=')) continue;
      final RegExpMatch? urlMatch = RegExp(r'data="([^"]+)"').firstMatch(attrs);
      if (urlMatch == null) continue;
      final String block = match.group(2) ?? '';
      String title = _firstClassText(block, 'overHidden2');
      final String status = _firstClassText(block, 'status');
      if (title.isEmpty) title = _plain(block);
      if (title.isEmpty) continue;
      entries.add(
        _WorkEntry(
          title: _unescape(title),
          status: status,
          url: Uri.decodeFull(_unescape(urlMatch.group(1)!)),
        ),
      );
    }
    return entries;
  }

  String _firstClassText(String block, String classWord) {
    final RegExpMatch? match = RegExp(
      '<[^>]*class="[^"]*\\b$classWord\\b[^"]*"[^>]*>([\\s\\S]*?)<',
    ).firstMatch(block);
    if (match == null) return '';
    return _plain(match.group(1) ?? '');
  }

  String _hidden(String html, String id) {
    final RegExp pattern = RegExp(
      'id="$id"[^>]*?value="([^"]*)"|value="([^"]*)"[^>]*?id="$id"',
    );
    final RegExpMatch? match = pattern.firstMatch(html);
    if (match == null) return '';
    return match.group(1) ?? match.group(2) ?? '';
  }

  bool _isDone(String status) {
    for (final String mark in _doneMarks) {
      if (status.contains(mark)) return true;
    }
    return false;
  }

  DateTime? _parseDeadline(String html) {
    final String text = _plain(html);
    RegExpMatch? match = RegExp(
      r'作答时间[:：]\s*(\d{1,2}-\d{1,2}\s+\d{1,2}:\d{2})\s*至\s*(\d{1,2}-\d{1,2}\s+\d{1,2}:\d{2})',
    ).firstMatch(text);
    if (match != null) return _nearestDateTime(match.group(2)!);
    match = RegExp(
      r'(?:截止时间|结束时间)[:：]\s*(\d{1,2}-\d{1,2}\s+\d{1,2}:\d{2})',
    ).firstMatch(text);
    if (match != null) return _nearestDateTime(match.group(1)!);
    return null;
  }

  DateTime? _nearestDateTime(String monthDay) {
    final RegExpMatch? match =
        RegExp(r'(\d{1,2})-(\d{1,2})\s+(\d{1,2}):(\d{2})').firstMatch(monthDay);
    if (match == null) return null;
    final int month = int.parse(match.group(1)!);
    final int day = int.parse(match.group(2)!);
    final int hour = int.parse(match.group(3)!);
    final int minute = int.parse(match.group(4)!);
    final DateTime now = DateTime.now();
    DateTime? best;
    for (final int year in <int>[now.year - 1, now.year, now.year + 1]) {
      try {
        final DateTime candidate = DateTime(year, month, day, hour, minute);
        if (best == null ||
            candidate.difference(now).inDays.abs() <
                best.difference(now).inDays.abs()) {
          best = candidate;
        }
      } catch (_) {
        // ignore invalid date
      }
    }
    return best;
  }

  DateTime? _parseExamStart(String text) {
    final DateTime? date = _parseExamDate(text);
    final RegExpMatch? time =
        RegExp(r'(\d{1,2}):(\d{2})').firstMatch(text);
    if (date == null || time == null) return date;
    return DateTime(
      date.year,
      date.month,
      date.day,
      int.parse(time.group(1)!),
      int.parse(time.group(2)!),
    );
  }

  DateTime? _parseExamEnd(String text, DateTime? start) {
    final Iterable<RegExpMatch> fullDates = RegExp(
      r'(\d{4})[-/年](\d{1,2})[-/月](\d{1,2})',
    ).allMatches(text);
    DateTime? date;
    if (fullDates.isNotEmpty) {
      final RegExpMatch lastDate = fullDates.last;
      try {
        date = DateTime(
          int.parse(lastDate.group(1)!),
          int.parse(lastDate.group(2)!),
          int.parse(lastDate.group(3)!),
        );
      } catch (_) {
        date = null;
      }
    }
    date ??= _parseExamDate(text);
    if (date == null) return start;
    final Iterable<RegExpMatch> times =
        RegExp(r'(\d{1,2}):(\d{2})').allMatches(text);
    if (times.isEmpty) return start;
    final RegExpMatch last = times.last;
    final DateTime end = DateTime(
      date.year,
      date.month,
      date.day,
      int.parse(last.group(1)!),
      int.parse(last.group(2)!),
    );
    if (start != null && end.isBefore(start)) {
      return end.add(const Duration(days: 1));
    }
    return end;
  }

  DateTime? _parseExamDate(String text) {
    RegExpMatch? match = RegExp(
      r'(\d{4})[-/年](\d{1,2})[-/月](\d{1,2})',
    ).firstMatch(text);
    if (match != null) {
      try {
        return DateTime(
          int.parse(match.group(1)!),
          int.parse(match.group(2)!),
          int.parse(match.group(3)!),
        );
      } catch (_) {
        return null;
      }
    }

    match = RegExp(r'(\d{1,2})-(\d{1,2})').firstMatch(text);
    if (match == null) return null;
    final int month = int.parse(match.group(1)!);
    final int day = int.parse(match.group(2)!);
    final DateTime now = DateTime.now();
    DateTime? best;
    for (final int year in <int>[now.year - 1, now.year, now.year + 1]) {
      try {
        final DateTime candidate = DateTime(year, month, day);
        if (best == null ||
            candidate.difference(now).inDays.abs() <
                best.difference(now).inDays.abs()) {
          best = candidate;
        }
      } catch (_) {
        // ignore
      }
    }
    return best;
  }

  DateTime? _parseNoticeDeadline(String text) {
    final RegExpMatch? match = RegExp(
      r'(?:结束时间|截止时间)\s*[:：]\s*(\d{4})[-/](\d{1,2})[-/](\d{1,2})\s+(\d{1,2}):(\d{2})',
    ).firstMatch(text);
    if (match == null) return null;
    try {
      return DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
        int.parse(match.group(4)!),
        int.parse(match.group(5)!),
      );
    } catch (_) {
      return null;
    }
  }

  String _courseFromExam(String name) {    final RegExpMatch? match = RegExp(r'[《【\[]([^》】\]]+)[》】\]]').firstMatch(name);
    return match == null ? '' : match.group(1)!;
  }

  String _plain(String html) {
    return html
        .replaceAll(RegExp(r'<script[\s\S]*?</script>|<style[\s\S]*?</style>'), ' ')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String _unescape(String text) {
    return text
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ');
  }
}
