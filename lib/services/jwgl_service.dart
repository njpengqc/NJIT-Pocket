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

/// 一次页面内请求的结果，同时保留下最终页面标题和地址，便于给出可定位的错误。
class _PageResult {
  const _PageResult({
    this.text = '',
    this.status = 0,
    this.url = '',
    this.title = '',
  });

  final String text;
  final int status;
  final String url;
  final String title;

  bool get hasText => text.trim().isNotEmpty;
}

class _TextResult {
  const _TextResult({
    this.text = '',
    this.url = '',
    this.title = '',
  });

  final String text;
  final String url;
  final String title;
}

class JwglService {
  JwglService._();

  static final JwglService instance = JwglService._();

  static const String _baseKey = 'jwgl_base_v2';
  static const String menuPath = '/jwglxt/xtgl/index_initMenu.html';
  static const String examPath =
      '/jwglxt/kwgl/kscx_cxXsksxxIndex.html?gnmkdm=N358105&layout=default';
  static const String profilePath =
      '/jwglxt/xsxxxggl/xsgrxxwh_cxXsGrxx.html?gnmkdm=N100801&layout=default';
  static const String timetablePath =
      '/jwglxt/kbcx/xskbcx_cxXskbcxIndex.html?gnmkdm=N2151&layout=default';
  static const String timetableAltPath =
      '/jwglxt/kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151&layout=default';

  /// 课表数据的真实接口：页面里的查询按钮最终请求的就是这个地址。
  static const String timetableDataPath =
      '/jwglxt/kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151';

  static const String examJs = '''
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

  static const String profileJs = r'''
(function(){
  var pairs = {};
  function clean(value){ return (value || '').replace(/\s+/g, ' ').trim(); }
  function put(key, value){
    key = clean(key).replace(/[:：*]/g, '');
    value = clean(value);
    if (!key || !value || key.length > 14 || pairs[key]) return;
    pairs[key] = value;
  }
  var rows = document.querySelectorAll('tr');
  for (var r = 0; r < rows.length; r++) {
    var cells = rows[r].querySelectorAll('th,td');
    if (cells.length >= 2) put(cells[0].innerText, cells[1].innerText);
  }
  var labels = document.querySelectorAll('label');
  for (var l = 0; l < labels.length; l++) {
    var parent = labels[l].parentElement;
    if (!parent) continue;
    var valueEl = parent.querySelector('.form-control-static,input,.value,.detail-value');
    if (valueEl) put(labels[l].innerText, valueEl.value || valueEl.innerText);
  }
  function byId(id){
    var el = document.querySelector('#' + id + ' .form-control-static');
    return el ? clean(el.innerText) : '';
  }
  function find(labels){
    for (var k in pairs) {
      for (var i = 0; i < labels.length; i++) {
        if (k.indexOf(labels[i]) >= 0) return pairs[k];
      }
    }
    return '';
  }
  var bodyText = clean(document.body ? document.body.innerText : '');
  function fromText(labels){
    for (var i = 0; i < labels.length; i++) {
      var match = bodyText.match(new RegExp(labels[i] + '[\\s:：]*([^\\s]{1,24})'));
      if (match && match[1]) return match[1];
    }
    return '';
  }
  function pick(labels, id){
    var value = find(labels);
    if (!value && id) value = byId(id);
    if (!value) value = fromText(labels);
    return value;
  }
  return JSON.stringify({
    name: pick(['姓名'], ''),
    studentId: pick(['学号'], ''),
    college: pick(['学院', '院系', '系部'], 'col_jg_id'),
    major: pick(['专业'], 'col_zyh_id'),
    className: pick(['班级'], 'col_bh_id'),
    grade: pick(['年级'], 'col_njdm_id')
  });
})();
''';

  static const String _trainingTabJs = r'''
(function(){
  var wanted = ['培养方案'];
  var nodes = document.querySelectorAll('a, li, span, div[role="tab"], button');
  for (var i = 0; i < nodes.length; i++) {
    var t = (nodes[i].innerText || nodes[i].textContent || '').replace(/\s/g, '');
    if (!t || t.length > 12) continue;
    for (var k = 0; k < wanted.length; k++) {
      if (t === wanted[k]) {
        try { nodes[i].click(); return 'CLICKED'; } catch (e) {}
      }
    }
  }
  return 'NO';
})();
''';

  static const String _trainingQueryJs = r'''
(function(){
  var nodes = document.querySelectorAll('button, a, input[type="button"], input[type="submit"], span');
  for (var i = 0; i < nodes.length; i++) {
    var t = (nodes[i].innerText || nodes[i].value || '').replace(/\s/g, '');
    if (t === '查询' || t === '搜索') {
      try { nodes[i].click(); return 'CLICKED'; } catch (e) {}
    }
  }
  return 'NO';
})();
''';

  static const String _trainingTextJs = r'''
(function(){
  function textOf(el){ return el ? (el.innerText || '').trim() : ''; }
  var text = '';
  var selectors = [
    '#content_xsxxgl_pyfaxx',
    '#pyfa_content',
    '.pyfa-content',
    '#pyfaContent',
    '.tab-pane.active',
    '#tabContent .active'
  ];
  for (var i = 0; i < selectors.length; i++) {
    var el = document.querySelector(selectors[i]);
    if (el) {
      var value = textOf(el);
      if (value.replace(/\s/g, '').length > 20) { text = value; break; }
    }
  }
  if (!text) {
    var all = document.querySelectorAll('div, section, table');
    for (var j = 0; j < all.length; j++) {
      var value = textOf(all[j]);
      if (value.indexOf('培养方案') < 0) continue;
      if (value.length < 60 || value.length > 12000) continue;
      if (all[j].querySelectorAll('div, table').length > 40) continue;
      text = value;
      break;
    }
  }
  var frames = [];
  var frameNodes = document.querySelectorAll('iframe');
  for (var k = 0; k < frameNodes.length; k++) {
    var src = frameNodes[k].src || '';
    if (src && frames.indexOf(src) < 0) frames.push(src);
  }
  return JSON.stringify({ text: text, frames: frames });
})();
''';

  static const String _menuLinksJs = r'''
(function(){
  var out = [];
  var seen = {};
  function scan(doc, base){
    if (!doc) return;
    var nodes = doc.querySelectorAll('a[href]');
    for (var i = 0; i < nodes.length; i++) {
      var node = nodes[i];
      var text = (node.innerText || node.textContent || node.title || '').replace(/\s/g, '');
      if (!text || text.length > 40) continue;
      var href = node.getAttribute('href') || '';
      if (!href || href.indexOf('javascript:') === 0 || href === '#') continue;
      try { href = new URL(href, base).href; } catch (e) { continue; }
      if (seen[href]) continue;
      seen[href] = 1;
      out.push({ t: text, h: href });
    }
  }
  scan(document, location.href);
  // 部分版本的正方把左侧菜单放在同源 iframe 里，需要一并扫描。
  for (var i = 0; i < window.frames.length; i++) {
    try {
      scan(window.frames[i].document, window.frames[i].location.href);
    } catch (e) {}
  }
  return JSON.stringify(out);
})();
''';

  static const String _pageInfoJs = r'''
(function(){
  return JSON.stringify({
    url: location.href,
    title: document.title || ''
  });
})();
''';

  static const String _fetchStateJs = r'''
JSON.stringify(window.__njitFetch || null)
''';

  static const String _termJs = r'''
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

  static const String _timetableJs = r'''
(function(){
  var out = [];
  document.querySelectorAll('#kblist_table tbody[id^="xq_"]').forEach(function(tbody){
    var day = parseInt(tbody.id.substring(3), 10);
    if (!day || day < 1 || day > 7) return;
    tbody.querySelectorAll('td[id^="jc_"]').forEach(function(td){
      var match = td.id.match(/^jc_\d+-(\d+)-(\d+)$/);
      if (!match) return;
      var start = parseInt(match[1], 10);
      var end = parseInt(match[2], 10);
      td.querySelectorAll('.timetable_con').forEach(function(div){
        var titleEl = div.querySelector('u.title');
        var name = titleEl ? (titleEl.innerText || '').trim() : '';
        if (!name) return;
        var text = (div.innerText || '').replace(/\s+/g, ' ');
        function pick(re){
          var m = text.match(re);
          return m ? m[1].trim() : '';
        }
        var weeksText = pick(/周数[:：]\s*([0-9,，\-]+\s*周?)/);
        if (!weeksText) weeksText = pick(/\((\d+-\d+)节\)/);
        out.push({
          name: name,
          teacher: pick(/教师\s*[:：]\s*(.*?)(?:\s+教学班|\s+$)/),
          classroom: pick(/上课地点[:：]\s*(.*?)(?:\s+教师|\s+教学班|\s+$)/),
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

  /// 校内、校外分别缓存，避免切换网络后继续使用上一个网络解析出的地址。
  String _cacheKey(bool onCampus) => '${_baseKey}_${onCampus ? 'in' : 'out'}';

  Future<String> _baseUrl({required bool onCampus}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? cached = prefs.getString(_cacheKey(onCampus));
    if (cached != null && _usableBase(cached, onCampus)) return cached;
    if (cached != null) await prefs.remove(_cacheKey(onCampus));

    // 先通过信息门户「教务系统」建立教务登录态，再取回可用的教务根地址。
    // 直接打开教务登录页会要求滑块验证，门户应用入口通常已完成单点登录。
    String? appUrl;
    try {
      appUrl = await PortalService.instance.launchApp(
        PortalService.jwglAppId,
        intranet: onCampus,
      );
    } catch (_) {
      appUrl = null;
    }
    final String? base = _baseFrom(appUrl);
    if (base != null) {
      await prefs.setString(_cacheKey(onCampus), base);
      return base;
    }

    if (onCampus) {
      // 不缓存直连兜底地址：它可能只是未登录时的跳转地址。
      return 'http://jwjxnew.njit.edu.cn';
    }
    throw JwglException('无法进入教务系统，请先登录信息门户后重试');
  }

  /// 通过门户应用入口重新建立教务登录态。
  Future<bool> _refreshSession({required bool onCampus}) async {
    try {
      final String? appUrl = await PortalService.instance.launchApp(
        PortalService.jwglAppId,
        intranet: onCampus,
      );
      final String? base = _baseFrom(appUrl);
      if (base != null) {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString(_cacheKey(onCampus), base);
        return true;
      }
    } catch (_) {
      // ignore
    }
    return false;
  }

  /// 教务首页是否真的打开了，而不是跳到统一身份认证登录页。
  Future<bool> _servicePageOk(String base) async {
    return await runHeadlessPage<bool>(
          url: '$base/jwglxt/xtgl/index_initMenu.html',
          timeout: const Duration(seconds: 30),
          action: (InAppWebViewController controller) async {
            await Future<void>.delayed(const Duration(milliseconds: 1200));
            final String url =
                (await controller.getUrl())?.toString() ?? '';
            if (url.contains('login_slogin') ||
                url.contains('authserver')) {
              return false;
            }
            final dynamic title =
                await controller.evaluateJavascript(source: 'document.title');
            if (title is String && title.contains('登录')) return false;
            return true;
          },
        ) ??
        false;
  }

  /// 取可用的教务根地址；登录态失效时先重新走一次门户应用。
  Future<String> _baseUrlWithSession({required bool onCampus}) async {
    String base = await _baseUrl(onCampus: onCampus);
    if (await _servicePageOk(base)) return base;

    await clearBaseCache();
    if (await _refreshSession(onCampus: onCampus)) {
      base = await _baseUrl(onCampus: onCampus);
      if (await _servicePageOk(base)) return base;
    }
    throw JwglException('教务登录已失效，请重新登录信息门户后重试');
  }

  /// 从门户返回的业务地址里截出教务根地址（/jwglxt 之前的部分）。
  String? _baseFrom(String? url) {
    if (url == null || url.isEmpty) return null;
    final int index = url.toLowerCase().indexOf('/jwglxt');
    if (index <= 0) return null;
    final String base = url.substring(0, index);
    if (!_usableBase(base, true)) return null;
    if (base.contains('login') || base.contains('authserver')) return null;
    return base;
  }

  /// 校外必须使用 WebVPN 地址；直接访问 jwjxnew 在校园网外不可达。
  bool _usableBase(String base, bool onCampus) {
    if (!base.startsWith('http')) return false;
    if (base.toLowerCase().contains('login')) return false;
    if (onCampus) return true;
    return base.contains('/http/') ||
        base.contains('casb.njit.edu.cn') ||
        base.contains('webvpn');
  }

  ({int year, String term}) _academicTerm() {
    final DateTime now = DateTime.now();
    if (now.month >= 8) return (year: now.year, term: '3');
    if (now.month == 1) return (year: now.year - 1, term: '3');
    return (year: now.year - 1, term: '12');
  }

  String _fetchJs(String apiUrl, String body) => '''
(function(){
  window.__njitFetch = {done:false, status:0, text:''};
  try {
    fetch(${jsonEncode(apiUrl)}, {
      method: 'POST',
      credentials: 'include',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        'X-Requested-With': 'XMLHttpRequest'
      },
      body: ${jsonEncode(body)}
    }).then(function(response){
      return response.text().then(function(text){
        window.__njitFetch = {
          done: true,
          status: response.status,
          text: text,
          url: response.url
        };
      });
    }).catch(function(error){
      window.__njitFetch = {
        done: true,
        status: -1,
        text: String(error),
        url: ''
      };
    });
    return 'STARTED';
  } catch (error) {
    window.__njitFetch = {done:true, status:-2, text:String(error), url:''};
    return 'ERROR';
  }
})();
''';

  Future<_PageResult> _fetchJsonOnPage({
    required String base,
    required String pagePath,
    required String apiUrl,
    required String body,
  }) async {
    final String pageUrl = pagePath.startsWith('http') ? pagePath : '$base$pagePath';
    final _PageResult? result = await runHeadlessPage<_PageResult>(
      url: pageUrl,
      timeout: const Duration(seconds: 45),
      action: (InAppWebViewController controller) async {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        for (int attempt = 0; attempt < 2; attempt++) {
          await controller.evaluateJavascript(source: _fetchJs(apiUrl, body));
          for (int i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 350));
            final Map<String, dynamic>? state = _decodeMap(
              await controller.evaluateJavascript(source: _fetchStateJs),
            );
            if (state == null || state['done'] != true) continue;
            final (String, String) info = await _pageInfo(controller);
            return _PageResult(
              text: (state['text'] ?? '').toString(),
              status: (state['status'] as num?)?.toInt() ?? 0,
              url: info.$1,
              title: info.$2,
            );
          }
        }
        final (String, String) info = await _pageInfo(controller);
        return _PageResult(url: info.$1, title: info.$2);
      },
    );
    return result ?? const _PageResult();
  }

  Future<(String, String)> _pageInfo(
    InAppWebViewController controller,
  ) async {
    try {
      final Map<String, dynamic>? map = _decodeMap(
        await controller.evaluateJavascript(source: _pageInfoJs),
      );
      return (
        (map?['url'] ?? '').toString(),
        (map?['title'] ?? '').toString(),
      );
    } catch (_) {
      return ('', '');
    }
  }

  Map<String, dynamic>? _decodeMap(dynamic raw) {
    if (raw is Map) return raw.cast<String, dynamic>();
    if (raw is! String || raw.isEmpty) return null;
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is Map) return decoded.cast<String, dynamic>();
    } catch (_) {
      // ignore
    }
    return null;
  }

  dynamic _tryDecode(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  bool _isLoginPage(_PageResult result) {
    final String url = result.url.toLowerCase();
    final String title = result.title;
    final String text = result.text;
    return url.contains('authserver') ||
        url.contains('login') ||
        title.contains('登录') ||
        text.contains('login_slogin') ||
        text.contains('统一身份认证');
  }

  String _shortUrl(String url) {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null) return url;
    final String value = uri.replace(query: '').toString();
    return value.length > 80 ? '${value.substring(0, 80)}…' : value;
  }

  String _failure(String what, _PageResult result) {
    if (_isLoginPage(result)) {
      return '教务登录已过期，请先回首页重新登录信息门户，再重试';
    }
    final List<String> lines = <String>['未能读取$what'];
    if (result.title.isNotEmpty) lines.add('页面：${result.title}');
    if (result.url.isNotEmpty) lines.add('地址：${_shortUrl(result.url)}');
    if (result.status > 0 && result.status != 200) {
      lines.add('状态码：${result.status}');
    }
    if (lines.length == 1) lines.add('请确认当前处于校园网，且已登录信息门户');
    return lines.join('\n');
  }

  bool _isLoginInfo(String url, String title) {
    final String lower = url.toLowerCase();
    return lower.contains('login') ||
        lower.contains('authserver') ||
        title.contains('登录') ||
        title.contains('统一身份认证');
  }

  Future<String?> _extract({
    required String path,
    required String script,
    required bool onCampus,
    String? preScript,
  }) async {
    for (int attempt = 0; attempt < 2; attempt++) {
      final String base = await _baseUrl(onCampus: onCampus);
      final String url = path.startsWith('http') ? path : '$base$path';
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
            if (result is String && result.isNotEmpty) {
              final (String, String) info = await _pageInfo(controller);
              if (_isLoginInfo(info.$1, info.$2)) return null;
              return result;
            }
          }
          return null;
        },
      );
      if (raw != null && raw.isNotEmpty) return raw;
      if (attempt == 0) {
        await clearBaseCache();
        await _refreshSession(onCampus: onCampus);
      }
    }
    throw JwglException('教务登录已失效，请重新登录信息门户后重试');
  }

  Future<List<ExamInfo>> fetchExams({required bool onCampus}) async {
    final String? raw = await _extract(
      path: examPath,
      script: examJs,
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
    final String base = await _baseUrlWithSession(onCampus: onCampus);
    final List<String> candidates = <String>[];
    try {
      candidates.addAll(await _discoverMenuUrls(base, '学籍信息'));
      candidates.addAll(await _discoverMenuUrls(base, '个人信息'));
    } catch (_) {
      // 菜单读取失败时继续尝试默认地址。
    }
    candidates.add('$base$profilePath');

    String? lastError;
    for (final String url in _dedupe(candidates).take(3)) {
      try {
        final String? raw = await _extract(
          path: url,
          script: profileJs,
          onCampus: onCampus,
        );
        final dynamic decoded = jsonDecode(raw!);
        if (decoded is! Map) continue;
        final StudentProfile profile = StudentProfile.fromJson(
          decoded.cast<String, dynamic>(),
        );
        if (profile.name.isNotEmpty || profile.studentId.isNotEmpty) {
          return profile;
        }
      } catch (error) {
        lastError = error.toString();
      }
    }
    throw JwglException(
      lastError ?? '未读取到个人信息，请确认已登录信息门户后重试',
    );
  }

  // ---------------------------------------------------------------- 课表

  Future<List<JwglTimetableCourse>> fetchTimetable({
    required bool onCampus,
  }) async {
    final String base = await _baseUrl(onCampus: onCampus);
    final ({int year, String term}) current = _academicTerm();

    // 不同版本的正方用 3/12 或 1/2 表示第一/第二学期，先试当前约定。
    final List<String> terms = <String>[
      current.term,
      current.term == '3' ? '1' : '2',
    ];

    _PageResult last = const _PageResult();
    bool emptyTerm = false;
    for (final String term in terms) {
      last = await _fetchJsonOnPage(
        base: base,
        pagePath: timetablePath,
        apiUrl: '$base$timetableDataPath',
        body: 'xnm=${current.year}&xqm=$term&kzlx=ck',
      );
      final dynamic decoded = _tryDecode(last.text);
      if (decoded is Map) {
        final dynamic kbList = decoded['kbList'];
        if (kbList is List && kbList.isNotEmpty) {
          final List<JwglTimetableCourse> courses = _parseKbList(kbList);
          if (courses.isNotEmpty) return courses;
        }
        if (kbList is List && kbList.isEmpty) emptyTerm = true;
      }
      if (_isLoginPage(last)) break;
    }

    // 接口不可用时回退到页面解析。
    for (final String path in <String>[timetablePath, timetableAltPath]) {
      try {
        final String? raw = await _extract(
          path: path,
          script: _timetableJs,
          onCampus: onCampus,
          preScript: _termJs,
        );
        final dynamic decoded = jsonDecode(raw!);
        if (decoded is List) {
          final List<JwglTimetableCourse> courses =
              _parseTimetableCourses(decoded);
          if (courses.isNotEmpty) return courses;
        }
      } catch (error) {
        if (error is JwglException && error.message.contains('登录')) {
          throw error;
        }
      }
    }

    if (_isLoginPage(last)) {
      await clearBaseCache();
    }
    if (emptyTerm && !_isLoginPage(last)) {
      throw JwglException('本学期教务课表为空，请确认已选课或学期是否正确');
    }
    throw JwglException(_failure('教务课表', last));
  }

  List<JwglTimetableCourse> _parseKbList(List<dynamic> items) {
    final List<JwglTimetableCourse> courses = <JwglTimetableCourse>[];
    for (final dynamic rawItem in items) {
      if (rawItem is! Map) continue;
      final Map<String, dynamic> item = rawItem.cast<String, dynamic>();
      final String name = (item['kcmc'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      final int day = int.tryParse((item['xqj'] ?? '').toString()) ?? 0;
      if (day < 1 || day > 7) continue;
      final String sections = (item['jcs'] ?? item['jc'] ?? '').toString();
      final ({int start, int end}) range = _parseSections(sections);
      courses.add(
        JwglTimetableCourse(
          name: name,
          teacher: (item['xm'] ?? item['jsxm'] ?? '').toString(),
          classroom: (item['cdmc'] ?? item['jxdd'] ?? '').toString(),
          day: day,
          startSection: range.start,
          endSection: range.end,
          weeks: _parseWeeks((item['zcd'] ?? '').toString()),
        ),
      );
    }
    return courses;
  }

  ({int start, int end}) _parseSections(String raw) {
    final RegExpMatch? match = RegExp(r'(\d+)\s*[-~至]\s*(\d+)').firstMatch(raw);
    if (match != null) {
      final int start = int.parse(match.group(1)!);
      final int end = int.parse(match.group(2)!);
      return (start: start, end: end < start ? start : end);
    }
    final int? single = int.tryParse(RegExp(r'\d+').firstMatch(raw)?.group(0) ?? '');
    final int value = (single ?? 1).clamp(1, 11).toInt();
    return (start: value, end: value);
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

  // ---------------------------------------------------------------- 培养方案

  Future<String> fetchTrainingPlan({required bool onCampus}) async {
    final String base = await _baseUrlWithSession(onCampus: onCampus);
    final List<String> candidates = <String>[];

    // 教务首页左侧菜单里就有「培养方案」的真实地址，优先按菜单找，
    // 不同学校、不同版本的正方路径并不一致，写死路径经常读不到。
    try {
      candidates.addAll(await _discoverMenuUrls(base, '培养方案'));
    } catch (_) {
      // 菜单读取失败时继续尝试常见地址。
    }
    candidates.add('$base/jwglxt/pyfa/pyfa_cxXsPyfa.html?gnmkdm=N1051');
    candidates.add('$base/jwglxt/pyfa/pyfa_cxXsPyfaIndex.html?gnmkdm=N1051');
    candidates.add('$base/jwglxt/pyfa/pyfa_cxXsPyfaIndex.html');
    candidates.add('$base$profilePath');

    _TextResult last = const _TextResult();
    for (final String url in _dedupe(candidates).take(4)) {
      final _TextResult? result = await _extractTraining(url);
      if (result == null) continue;
      last = result;
      if (result.text.isNotEmpty) return result.text;
      if (result.title.contains('登录') ||
          result.url.toLowerCase().contains('authserver')) {
        break;
      }
    }

    if (last.url.toLowerCase().contains('authserver') ||
        last.title.contains('登录')) {
      await clearBaseCache();
      throw JwglException('教务登录已过期，请先回首页重新登录信息门户，再重试');
    }
    final List<String> lines = <String>['暂未获取到培养方案'];
    if (last.title.isNotEmpty) lines.add('页面：${last.title}');
    if (last.url.isNotEmpty) lines.add('地址：${_shortUrl(last.url)}');
    lines.add('可能学校未向学生开放培养方案查询，或页面结构与其他学校不同');
    throw JwglException(lines.join('\n'));
  }

  List<String> _dedupe(List<String> values) {
    final List<String> out = <String>[];
    for (final String value in values) {
      if (value.isEmpty || out.contains(value)) continue;
      out.add(value);
    }
    return out;
  }

  Future<List<String>> _discoverMenuUrls(String base, String keyword) async {
    final List<String>? found = await runHeadlessPage<List<String>>(
      url: '$base$menuPath',
      timeout: const Duration(seconds: 45),
      action: (InAppWebViewController controller) async {
        final List<String> urls = <String>[];
        for (int i = 0; i < 5; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
          final dynamic raw =
              await controller.evaluateJavascript(source: _menuLinksJs);
          if (raw is! String || raw.isEmpty) continue;
          try {
            final dynamic decoded = jsonDecode(raw);
            if (decoded is List) {
              for (final dynamic item in decoded) {
                if (item is! Map) continue;
                final String text = (item['t'] ?? '').toString();
                final String href = (item['h'] ?? '').toString();
                if (!text.contains(keyword)) continue;
                if (!href.startsWith('http')) continue;
                if (!href.toLowerCase().contains('jwglxt')) continue;
                if (!urls.contains(href)) urls.add(href);
              }
            }
          } catch (_) {
            // ignore
          }
          if (urls.isNotEmpty) break;
        }
        return urls;
      },
    );
    return found ?? <String>[];
  }

  Future<_TextResult?> _extractTraining(String url) async {
    return runHeadlessPage<_TextResult>(
      url: url,
      timeout: const Duration(seconds: 55),
      action: (InAppWebViewController controller) async {
        await Future<void>.delayed(const Duration(milliseconds: 800));
        for (int i = 0; i < 3; i++) {
          await controller.evaluateJavascript(source: _trainingTabJs);
          await Future<void>.delayed(const Duration(milliseconds: 700));
          await controller.evaluateJavascript(source: _trainingQueryJs);
          await Future<void>.delayed(const Duration(milliseconds: 700));
        }

        String currentUrl = url;
        String currentTitle = '';
        for (int i = 0; i < 10; i++) {
          final (String, String) info = await _pageInfo(controller);
          currentUrl = info.$1.isEmpty ? currentUrl : info.$1;
          currentTitle = info.$2;

          final Map<String, dynamic>? map = _decodeMap(
            await controller.evaluateJavascript(source: _trainingTextJs),
          );
          final String text = (map?['text'] ?? '').toString().trim();
          if (_looksLikeTrainingPlan(text)) {
            return _TextResult(
              text: text,
              url: currentUrl,
              title: currentTitle,
            );
          }

          final dynamic frames = map?['frames'];
          if (frames is List && frames.isNotEmpty) {
            final String frame = frames.first.toString();
            if (frame.startsWith('http') && frame != currentUrl) {
              try {
                await controller.loadUrl(
                  urlRequest: URLRequest(url: WebUri(frame)),
                );
              } catch (_) {
                // ignore
              }
              await Future<void>.delayed(const Duration(seconds: 2));
              continue;
            }
          }
          await Future<void>.delayed(const Duration(milliseconds: 800));
        }
        return _TextResult(url: currentUrl, title: currentTitle);
      },
    );
  }

  bool _looksLikeTrainingPlan(String text) {
    if (text.length < 30) return false;
    if (text.contains('统一身份认证') || text.contains('请登录')) return false;
    return text.contains('学分') ||
        text.contains('课程') ||
        text.contains('培养目标') ||
        text.contains('毕业要求') ||
        text.contains('修读');
  }

  // ---------------------------------------------------------------- 解析工具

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
    if (raw.isEmpty) return <int>[];
    final String cleaned = raw
        .replaceAll(RegExp(r'[（(][^）)]*[）)]'), ' ')
        .replaceAll(RegExp(r'[^0-9,\-，、\s]'), ' ');
    for (String token in cleaned.split(RegExp(r'[,，、\s]+'))) {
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
    await prefs.remove(_cacheKey(true));
    await prefs.remove(_cacheKey(false));
  }

  /// 从用户手动登录后的教务地址里缓存根地址。
  Future<void> cacheBaseFromUrl(String url, {required bool onCampus}) async {
    final int index = url.toLowerCase().indexOf('/jwglxt');
    if (index <= 0) return;
    final String base = url.substring(0, index);
    if (!_usableBase(base, onCampus)) return;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cacheKey(onCampus), base);
  }
}
