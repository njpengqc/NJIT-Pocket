import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/jwgl_service.dart';

class JwglController extends ChangeNotifier {
  static const String _examKey = 'jwgl_exams_v1';
  static const String _profileKey = 'jwgl_profile_v1';

  List<ExamInfo> _exams = <ExamInfo>[];
  StudentProfile? _profile;
  bool _loadingExams = false;
  bool _loadingProfile = false;
  String? _examError;
  String? _profileError;
  bool _disposed = false;

  List<ExamInfo> get exams =>
      _exams.where((ExamInfo exam) => exam.upcoming).toList();

  StudentProfile? get profile => _profile;

  bool get loadingExams => _loadingExams;

  bool get loadingProfile => _loadingProfile;

  String? get examError => _examError;

  String? get profileError => _profileError;

  Future<void> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? examRaw = prefs.getString(_examKey);
      if (examRaw != null) {
        final dynamic decoded = jsonDecode(examRaw);
        if (decoded is List) {
          _exams = decoded
              .whereType<Map>()
              .map((Map e) => ExamInfo.fromJson(e.cast<String, dynamic>()))
              .toList();
        }
      }
      final String? profileRaw = prefs.getString(_profileKey);
      if (profileRaw != null) {
        final dynamic decoded = jsonDecode(profileRaw);
        if (decoded is Map<String, dynamic>) {
          _profile = StudentProfile.fromJson(decoded);
        }
      }
    } catch (_) {
      // ignore
    }
    _notify();
  }

  Future<void> loadExams({required bool onCampus, bool force = false}) async {
    if (_loadingExams) return;
    if (!force && _exams.isNotEmpty) return;
    _loadingExams = true;
    _examError = null;
    _notify();
    try {
      _exams = await JwglService.instance.fetchExams(onCampus: onCampus);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _examKey,
        jsonEncode(_exams.map((ExamInfo e) => e.toJson()).toList()),
      );
    } catch (error) {
      _examError = error.toString();
    } finally {
      _loadingExams = false;
      _notify();
    }
  }

  Future<void> loadProfile({
    required bool onCampus,
    bool force = false,
  }) async {
    if (_loadingProfile) return;
    if (!force && _profile != null) return;
    _loadingProfile = true;
    _profileError = null;
    _notify();
    try {
      _profile = await JwglService.instance.fetchProfile(onCampus: onCampus);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_profileKey, jsonEncode(_profile!.toJson()));
    } catch (error) {
      _profileError = error.toString();
    } finally {
      _loadingProfile = false;
      _notify();
    }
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
