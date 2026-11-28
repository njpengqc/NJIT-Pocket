/// 全局静态信息，发布新版本时与 pubspec.yaml 的 version 保持一致。
class AppInfo {
  const AppInfo._();

  static const String name = 'NJIT Pocket';
  static const String version = '1.0.1';
  static const String channel = 'Test';
  static const String school = '南京工程学院';
  static const String slogan = '一站式校园入口';

  static const String disclaimer =
      'NJIT Pocket 是由学生开发的非官方客户端，与南京工程学院官方无关。'
      '所有页面与数据均来自学校各官方业务系统，本应用不收集、不上传任何个人信息，'
      '也不会保存你的账号密码——登录凭据只存在于系统 WebView 的本地 Cookie 中。';

  static const String wechatHint =
      '一卡通、消息中心、场馆预约使用微信网页授权登录，微信会校验请求来源，'
      '只有微信 / 企业微信内置浏览器才能完成授权。这是平台限制，任何第三方 App 都无法绕过。';
}
