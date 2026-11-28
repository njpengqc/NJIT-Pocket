import 'dart:convert';
import 'dart:io';

import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:shared_preferences/shared_preferences.dart';

class ChaoxingException implements Exception {
  ChaoxingException(this.message);

  final String message;

  @override
  String toString() => message;
}

class XxtNotice {
  const XxtNotice({
    required this.id,
    required this.title,
    required this.content,
    required this.sender,
    required this.publishTime,
    required this.isRead,
  });

  final String id;
  final String title;
  final String content;
  final String sender;
  final String publishTime;
  final bool isRead;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'content': content,
        'sender': sender,
        'time': publishTime,
        'read': isRead,
      };

  factory XxtNotice.fromJson(Map<String, dynamic> json) {
    return XxtNotice(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      sender: (json['sender'] ?? '').toString(),
      publishTime: (json['time'] ?? '').toString(),
      isRead: json['read'] == true,
    );
  }
}

class _HttpResult {
  const _HttpResult(this.status, this.body);

  final int status;
  final String body;
}

/// 学习通（超星）只读客户端：登录 + 通知列表。
/// 协议来自开源项目 xxt-assistant 的公开结论，仅用于读取自己的通知。
class ChaoxingService {
  ChaoxingService._();

  static final ChaoxingService instance = ChaoxingService._();

  static const String _aesKey = 'u2oh6Vu^HWe4_AES';
  static const String _cookieKey = 'xxt_cookies_v1';
  static const String _ua =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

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

  bool get hasCookies => _cookies.isNotEmpty;

  String _encryptText(String text) {
    final encrypt.Key key = encrypt.Key.fromUtf8(_aesKey);
    final encrypt.IV iv = encrypt.IV.fromUtf8(_aesKey);
    final encrypt.Encrypter encrypter = encrypt.Encrypter(
      encrypt.AES(key, mode: encrypt.AESMode.cbc),
    );
    return encrypter.encrypt(text, iv: iv).base64;
  }

  void _captureCookies(HttpClientResponse response) {
    final List<String>? headers =
        response.headers[HttpHeaders.setCookieHeader];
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
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException();
      }
      data = decoded;
    } catch (_) {
      throw ChaoxingException('登录响应异常，可能需要验证码或网络异常');
    }

    if (data['status'] != true) {
      final String message =
          (data['msg2'] ?? data['msg'] ?? '账号或密码错误').toString();
      throw ChaoxingException(message);
    }
    await _saveCookies();
  }

  Future<List<XxtNotice>> fetchNotices({int limit = 30}) async {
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
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException();
      }
      data = decoded;
    } catch (_) {
      throw ChaoxingException('通知接口返回异常，登录态可能已失效');
    }

    if (data['status'] != true) {
      throw ChaoxingException(
        (data['msg'] ?? '登录态已失效，请重新登录').toString(),
      );
    }

    final List<XxtNotice> items = <XxtNotice>[];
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
          XxtNotice(
            id: id.isEmpty ? title.hashCode.toString() : id,
            title: title.isEmpty ? '(无标题通知)' : title,
            content: content,
            sender: (raw['createrName'] ?? '').toString(),
            publishTime: (raw['completeTime'] ?? '').toString(),
            isRead: raw['isread'] == true,
          ),
        );
      }
    }
    await _saveCookies();
    return items.take(limit).toList(growable: false);
  }

  String _plain(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
