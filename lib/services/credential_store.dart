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
    try {
      final String? username =
          await _channel.invokeMethod<String>('readSecret', <String, dynamic>{
        'key': _userKey,
      });
      final String? password =
          await _channel.invokeMethod<String>('readSecret', <String, dynamic>{
        'key': _passKey,
      });
      if (username == null || password == null || username.isEmpty) return null;
      return SavedCredential(username: username, password: password);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String username, String password) async {
    try {
      await _channel.invokeMethod<bool>('saveSecret', <String, dynamic>{
        'key': _userKey,
        'value': username,
      });
      await _channel.invokeMethod<bool>('saveSecret', <String, dynamic>{
        'key': _passKey,
        'value': password,
      });
    } catch (_) {
      // 安全存储不可用时忽略，不影响本次登录。
    }
  }

  static Future<void> clear() async {
    try {
      await _channel.invokeMethod<bool>('deleteSecret', <String, dynamic>{
        'key': _userKey,
      });
      await _channel.invokeMethod<bool>('deleteSecret', <String, dynamic>{
        'key': _passKey,
      });
    } catch (_) {
      // ignore
    }
  }
}
