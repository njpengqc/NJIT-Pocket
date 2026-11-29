import 'package:flutter/material.dart';

/// 入口所属分区，首页按分区渲染。
enum SiteCategory {
  study('学习教务', Icons.school_rounded),
  life('校园生活', Icons.emoji_food_beverage_rounded);

  const SiteCategory(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// 入口打开方式。
enum SiteKind {
  /// 在内置浏览器中打开。
  web,

  /// 校历等需要解析图片的专用页面。
  calendar,

  /// 学习通通知等原生页面。
  notice,
}

/// 一个校园服务入口。
///
/// [intranetUrl] / [extranetUrl] 同时存在时，App 会根据当前网络自动选择：
/// 校内网走 [intranetUrl]，校外走 [extranetUrl]。
class Site {
  const Site({
    required this.id,
    required this.name,
    required this.summary,
    required this.category,
    required this.icon,
    required this.colors,
    required this.url,
    this.intranetUrl,
    this.extranetUrl,
    this.requiresWeChat = false,
    this.viaPortal = false,
    this.comingSoon = false,
    this.kind = SiteKind.web,
    this.note,
  });

  /// 稳定标识，用于收藏与"上次访问"的持久化，发布后不要修改。
  final String id;

  final String name;

  /// 卡片上的一句话说明。
  final String summary;

  final SiteCategory category;

  final IconData icon;

  /// 图标底色渐变（两个颜色）。
  final List<Color> colors;

  /// 兜底地址。
  final String url;

  /// 校内网地址（可选）。
  final String? intranetUrl;

  /// 校外地址（可选）。
  final String? extranetUrl;

  /// 该站点只能在微信 / 企业微信内完成授权登录。
  final bool requiresWeChat;

  /// 该站点需要先在信息门户完成登录。
  final bool viaPortal;

  /// 功能尚未开放，点击只提示「敬请期待」。
  final bool comingSoon;

  /// 打开方式。
  final SiteKind kind;

  /// 进入站点后展示的提示。
  final String? note;

  /// 是否同时具备校内、校外两个地址。
  bool get hasDualUrl => intranetUrl != null && extranetUrl != null;

  /// 站点是否依赖校园网。
  bool get prefersIntranet => intranetUrl != null;

  /// 站点默认地址。
  String get primaryUrl => extranetUrl ?? intranetUrl ?? url;

  /// 根据网络环境解析出要加载的地址。
  String resolveUrl({required bool onCampus}) {
    if (onCampus && intranetUrl != null) return intranetUrl!;
    return extranetUrl ?? url;
  }

  /// 与 [current] 不同的另一个地址（用于加载失败后切换）。
  String? alternateUrl(String current) {
    if (!hasDualUrl) return null;
    final onIntranet = current.startsWith(intranetUrl!);
    return onIntranet ? extranetUrl : intranetUrl;
  }

  /// 展示在站点标题下方的小字。
  String get hostLabel {
    final uri = Uri.tryParse(primaryUrl);
    if (uri == null) return primaryUrl;
    return uri.host;
  }
}
