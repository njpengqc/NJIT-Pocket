import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/xxt_item.dart';
import '../services/chaoxing_service.dart';
import '../services/credential_store.dart';

/// 学习通作业 / 考试 / 通知：只在用户手动刷新时请求；数据缓存到本地，
/// 过久未刷新会提示过期。
class ChaoxingController extends ChangeNotifier {
  static const String _cacheKey = 'xxt_items_v2';
  static const String _refreshKey = 'xxt_last_refresh_v2';
  static const String _attemptKey = 'xxt_last_attempt';
  static const String _cooldownKey = 'xxt_cooldown_minutes';
  static const String _userKey = 'xxt_user';
  static const String _passKey = 'xxt_pass';
  static const Duration staleAfter = Duration(hours: 6);

  bool _busy = false;
  bool _loggedIn = false;
  String? _username;
  String? _message;
  List<XxtItem> _items = <XxtItem>[];
  DateTime? _lastRefresh;
  DateTime? _lastAttempt;
  int _cooldownMinutes = 5;
  bool _disposed = false;

  bool get isBusy => _busy;

  bool get isLoggedIn => _loggedIn;

  String? get username => _username;

  String? get message => _message;

  List<XxtItem> get items => List<XxtItem>.unmodifiable(_items);

  /// 信息页优先展示：未截止的考试 / 作业按时间排序，其次通知。
  List<XxtItem> get priorityItems {
    final DateTime now = DateTime.now();
    final List<XxtItem> list = _items
        .where((XxtItem item) =>
            item.deadline == null || item.deadline!.isAfter(now))
        .toList();
    list.sort((XxtItem a, XxtItem b) {
      final int kindRank = _kindRank(a.kind).compareTo(_kindRank(b.kind));
      if (kindRank != 0) return kindRank;
      final DateTime? ad = a.deadline;
      final DateTime? bd = b.deadline;
      if (ad != null && bd != null) return ad.compareTo(bd);
      if (ad != null) return -1;
      if (bd != null) return 1;
      return 0;
    });
    return list;
  }

  int _kindRank(XxtKind kind) {
    switch (kind) {
      case XxtKind.exam:
        return 0;
      case XxtKind.homework:
        return 1;
      case XxtKind.notice:
        return 2;
    }
  }

  DateTime? get lastRefresh => _lastRefresh;

  int get cooldownMinutes => _cooldownMinutes;

  bool get hasCache => _items.isNotEmpty;

  bool get isStale =>
      _lastRefresh == null ||
      DateTime.now().difference(_lastRefresh!) > staleAfter;

  int countOf(XxtKind kind) =>
      _items.where((XxtItem item) => item.kind == kind).length;

  int get urgentCount =>
      _items.where((XxtItem item) => item.urgent || (item.deadline != null && !item.expired && item.deadline!.difference(DateTime.now()) <= const Duration(hours: 24))).length;

  Duration get cooldownRemaining {
    final DateTime? last = _lastAttempt;
    if (last == null) return Duration.zero;
    final DateTime next = last.add(Duration(minutes: _cooldownMinutes));
    final Duration left = next.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      _cooldownMinutes = prefs.getInt(_cooldownKey) ?? 5;
      final int? refreshMs = prefs.getInt(_refreshKey);
      final int? attemptMs = prefs.getInt(_attemptKey);
      if (refreshMs != null) {
        _lastRefresh = DateTime.fromMillisecondsSinceEpoch(refreshMs);
      }
      if (attemptMs != null) {
        _lastAttempt = DateTime.fromMillisecondsSinceEpoch(attemptMs);
      }
      final String? raw = prefs.getString(_cacheKey);
      if (raw != null && raw.isNotEmpty) {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is List) {
          _items = decoded
              .whereType<Map>()
              .map((Map item) => XxtItem.fromJson(item.cast<String, dynamic>()))
              .toList();
        }
      }
    } catch (_) {
      // ignore
    }

    _username = await CredentialStore.readValue(_userKey);
    _loggedIn = _username != null;
    _notify();
  }

  Future<void> login(
    String username,
    String password, {
    bool remember = true,
  }) async {
    if (_busy) return;
    _busy = true;
    _message = null;
    _notify();
    try {
      await ChaoxingService.instance.login(username, password);
      _loggedIn = true;
      _username = username;
      if (remember) {
        await CredentialStore.writeValue(_userKey, username);
        await CredentialStore.writeValue(_passKey, password);
      }
      await _fetchAndStore();
    } on ChaoxingException catch (error) {
      _message = error.message;
      _loggedIn = false;
    } catch (error) {
      _message = '登录失败：$error';
      _loggedIn = false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<bool> refresh({bool force = false}) async {
    if (_busy) return false;

    if (!force) {
      final Duration remaining = cooldownRemaining;
      if (remaining > Duration.zero) {
        _message = '刷新过于频繁，请 ${_formatDuration(remaining)} 后再试';
        _notify();
        return false;
      }
    }

    _busy = true;
    _message = null;
    _lastAttempt = DateTime.now();
    _notify();

    try {
      if (!_loggedIn) await _autoLogin();
      await _fetchAndStore();
      return true;
    } on ChaoxingException catch (error) {
      _message = error.message;
      if (error.message.contains('登录') || error.message.contains('失效')) {
        _loggedIn = false;
      }
      return false;
    } catch (error) {
      _message = '刷新失败：$error';
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<void> setCooldown(int minutes) async {
    _cooldownMinutes = minutes;
    _notify();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_cooldownKey, minutes);
    } catch (_) {
      // ignore
    }
  }

  Future<void> logout() async {
    await ChaoxingService.instance.clearSession();
    await CredentialStore.deleteValue(_userKey);
    await CredentialStore.deleteValue(_passKey);
    _loggedIn = false;
    _username = null;
    _items = <XxtItem>[];
    _lastRefresh = null;
    _lastAttempt = null;
    _message = '已退出学习通账号';
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheKey);
      await prefs.remove(_refreshKey);
      await prefs.remove(_attemptKey);
    } catch (_) {
      // ignore
    }
    _notify();
  }

  void clearMessage() {
    if (_message == null) return;
    _message = null;
    _notify();
  }

  Future<void> _autoLogin() async {
    final String? username = await CredentialStore.readValue(_userKey);
    final String? password = await CredentialStore.readValue(_passKey);
    if (username == null || password == null) {
      throw ChaoxingException('请先登录学习通账号');
    }
    await ChaoxingService.instance.login(username, password);
    _loggedIn = true;
    _username = username;
  }

  Future<void> _fetchAndStore() async {
    final List<XxtItem> items = await ChaoxingService.instance.fetchAll();
    _items = items;
    _lastRefresh = DateTime.now();
    _message = items.isEmpty
        ? '没有获取到内容，可能需要验证码，或课程启用了人脸识别'
        : null;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode(items.map((XxtItem item) => item.toJson()).toList()),
      );
      await prefs.setInt(_refreshKey, _lastRefresh!.millisecondsSinceEpoch);
      await prefs.setInt(
        _attemptKey,
        (_lastAttempt ?? DateTime.now()).millisecondsSinceEpoch,
      );
    } catch (_) {
      // ignore
    }
  }

  String _formatDuration(Duration duration) {
    final int minutes = duration.inMinutes;
    final int seconds = duration.inSeconds % 60;
    if (minutes > 0) return '$minutes 分 $seconds 秒';
    return '$seconds 秒';
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
