import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/jwgl_service.dart';

class JwglController extends ChangeNotifier {
  static const String _examKey = 'jwgl_exams_v1';
  static const String _profileKey = 'jwgl_profile_v1';

  List<ExamInfo> _exams = <ExamInfo>[];
  StudentProfile? _profile;
  String? _trainingPlan;
  bool _loadingExams = false;
  bool _loadingProfile = false;
  bool _loadingTraining = false;
  String? _examError;
  String? _profileError;
  String? _trainingError;
  bool _disposed = false;

  List<ExamInfo> get exams =>
      _exams.where((ExamInfo exam) => exam.upcoming).toList();

  StudentProfile? get profile => _profile;

  String? get trainingPlan => _trainingPlan;

  bool get loadingTraining => _loadingTraining;

  String? get trainingError => _trainingError;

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
  }) async {    if (_loadingProfile) return;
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

  Future<void> loadTrainingPlan({required bool onCampus}) async {
    if (_loadingTraining) return;
    _loadingTraining = true;
    _trainingError = null;
    _notify();
    try {
      _trainingPlan =
          await JwglService.instance.fetchTrainingPlan(onCampus: onCampus);
    } catch (error) {
      _trainingError = error.toString();
    } finally {
      _loadingTraining = false;
      _notify();
    }
  }

  Future<void> autoRefresh({required bool onCampus}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final int last = prefs.getInt('jwgl_auto_refresh_at') ?? 0;
    final DateTime now = DateTime.now();
    if (now.millisecondsSinceEpoch - last <
        const Duration(minutes: 5).inMilliseconds) {
      return;
    }
    await prefs.setInt('jwgl_auto_refresh_at', now.millisecondsSinceEpoch);
    await Future.wait(<Future<void>>[
      loadExams(onCampus: onCampus, force: true),
      loadProfile(onCampus: onCampus, force: true),
    ]);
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
