import 'package:flutter/services.dart';

class SavedCredential {
  const SavedCredential({required this.username, required this.password});

  final String username;
  final String password;
}

/// 账号密码保存在 Android Keystore 加密的本地存储里，不写明文。
/// iOS 暂未实现原生安全存储，读取会失败并退回为"不保存密码"。
class CredentialStore {
  CredentialStore._();

  static const MethodChannel _channel = MethodChannel('njit_pocket/native');
  static const String _userKey = 'portal_username';
  static const String _passKey = 'portal_password';

  static Future<SavedCredential?> read() async {
    final String? username = await readValue(_userKey);
    final String? password = await readValue(_passKey);
    if (username == null || password == null || username.isEmpty) return null;
    return SavedCredential(username: username, password: password);
  }

  static Future<void> save(String username, String password) async {
    await writeValue(_userKey, username);
    await writeValue(_passKey, password);
  }

  static Future<void> clear() async {
    await deleteValue(_userKey);
    await deleteValue(_passKey);
  }

  static Future<String?> readValue(String key) async {
    try {
      return await _channel.invokeMethod<String>('readSecret', <String, dynamic>{
        'key': key,
      });
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeValue(String key, String value) async {
    try {
      await _channel.invokeMethod<bool>('saveSecret', <String, dynamic>{
        'key': key,
        'value': value,
      });
    } catch (_) {
      // 安全存储不可用时忽略。
    }
  }

  static Future<void> deleteValue(String key) async {
    try {
      await _channel.invokeMethod<bool>('deleteSecret', <String, dynamic>{
        'key': key,
      });
    } catch (_) {
      // ignore
    }
  }
}
