import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SavedCredential {
  const SavedCredential({required this.username, required this.password});

  final String username;
  final String password;
}

/// 账号密码保存在系统安全存储（Android Keystore / iOS Keychain），不写明文。
class CredentialStore {
  CredentialStore._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _userKey = 'portal_username';
  static const String _passKey = 'portal_password';

  static Future<SavedCredential?> read() async {
    try {
      final String? username = await _storage.read(key: _userKey);
      final String? password = await _storage.read(key: _passKey);
      if (username == null || password == null || username.isEmpty) return null;
      return SavedCredential(username: username, password: password);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String username, String password) async {
    try {
      await _storage.write(key: _userKey, value: username);
      await _storage.write(key: _passKey, value: password);
    } catch (_) {
      // 安全存储不可用时忽略，不影响本次登录。
    }
  }

  static Future<void> clear() async {
    try {
      await _storage.delete(key: _userKey);
      await _storage.delete(key: _passKey);
    } catch (_) {
      // ignore
    }
  }
}
