import 'package:flutter/material.dart';

import '../models/site.dart';

/// 所有入口均来自 `常用网址.txt`，如学校调整域名只需改这里。
class Sites {
  const Sites._();

  static const List<Site> all = <Site>[
    Site(
      id: 'ehall',
      name: '信息门户',
      summary: '课表、成绩、缴费、办事大厅总入口',
      category: SiteCategory.study,
      icon: Icons.dashboard_rounded,
      colors: <Color>[Color(0xFF1B4B8A), Color(0xFF2F7BD6)],
      url: 'https://ehallsdp.njit.edu.cn',
      intranetUrl: 'http://ehall.njit.edu.cn',
      extranetUrl: 'https://ehallsdp.njit.edu.cn',
      note: '校内网自动使用 ehall.njit.edu.cn，校外自动切换到 ehallsdp.njit.edu.cn。',
    ),
    Site(
      id: 'jwgl',
      name: '教务系统',
      summary: '选课、成绩、考试与培养方案',
      category: SiteCategory.study,
      icon: Icons.assignment_rounded,
      colors: <Color>[Color(0xFF0F5C6B), Color(0xFF17A2B8)],
      url: 'http://jwjxnew.njit.edu.cn/jwglxt/xtgl/index_initMenu.html',
      viaPortal: true,
      note: '教务系统通过信息门户单点登录。校内直接打开；校外时 App 会从信息门户里'
          '自动取回 WebVPN 地址（casb.njit.edu.cn/http/webvpn...），因此需要先登录信息门户。',
    ),
    Site(
      id: 'calendar',
      name: '校历',
      summary: '按学年查看，图片可直接缩放',
      category: SiteCategory.study,
      icon: Icons.calendar_month_rounded,
      colors: <Color>[Color(0xFF6D3E9C), Color(0xFFA56CC8)],
      url: 'https://jwc.njit.edu.cn/jxrl/xxxl.htm',
      kind: SiteKind.calendar,
      note: '从教务处校历页面解析当前学年，默认打开本学期校历图片，支持双指缩放和双击放大。',
    ),
    Site(
      id: 'repair',
      name: '智慧报修',
      summary: '宿舍水电、家具、网络报修',
      category: SiteCategory.life,
      icon: Icons.handyman_rounded,
      colors: <Color>[Color(0xFFB45309), Color(0xFFF59E0B)],
      url: 'https://baoxiu.njit.edu.cn/mnjitrepair/index',
    ),
    Site(
      id: 'ecard',
      name: '校园一卡通',
      summary: '余额、消费流水、线上充值',
      category: SiteCategory.life,
      icon: Icons.credit_card_rounded,
      colors: <Color>[Color(0xFF0E7C66), Color(0xFF2BB673)],
      url: 'https://ecardoffline.njit.edu.cn/home/openHomePage',
      requiresWeChat: true,
      note: '一卡通平台的授权只认微信 / 企业微信内置浏览器，普通浏览器打开会被拒绝。',
    ),
    Site(
      id: 'message',
      name: '消息中心',
      summary: '学校通知、待办与消息提醒',
      category: SiteCategory.life,
      icon: Icons.notifications_active_rounded,
      colors: <Color>[Color(0xFFB02A37), Color(0xFFE4576A)],
      url: 'https://mess.njit.edu.cn/dist/',
      requiresWeChat: true,
      note: '消息中心依赖微信 / 企业微信的网页授权，请在微信中打开。',
    ),
    Site(
      id: 'xxt',
      name: '学习通',
      summary: '作业、考试与通知，手动刷新',
      category: SiteCategory.life,
      icon: Icons.notifications_none_rounded,
      colors: <Color>[Color(0xFF1E88E5), Color(0xFF42A5F5)],
      url: 'https://notice.chaoxing.com/pc/notice/myNotice',
      kind: SiteKind.notice,
      note: '只读取学习通通知，不提交作业、不参加考试。'
          '数据保存在本地，仅在手动刷新时访问学习通，不会后台定时抓取。',
    ),
    Site(
      id: 'vpn',
      name: 'VPN 访问',
      summary: '校外访问校内资源与配置说明',
      category: SiteCategory.study,
      icon: Icons.vpn_lock_rounded,
      colors: <Color>[Color(0xFF0F766E), Color(0xFF14B8A6)],
      url: 'https://it.njit.edu.cn/cyfw/xxfw1/xwfw.htm',
      note: '学校信息化中心的校外访问说明页；校外访问教务、报修等校内系统前，'
          '请先按页面说明连接学校 VPN 或使用 WebVPN。',
    ),
    Site(
      id: 'sports',
      name: '体育场馆预约',
      summary: '羽毛球、乒乓球等场地预约',
      category: SiteCategory.life,
      icon: Icons.sports_basketball_rounded,
      colors: <Color>[Color(0xFF9D174D), Color(0xFFEC4899)],
      url: 'https://booking.njit.edu.cn/sport/client/#/home',
      requiresWeChat: true,
      note: '预约系统登录时需要微信 / 企业微信授权，请先在微信中打开一次完成登录。',
    ),
  ];

  static Site? byId(String? id) {
    if (id == null) return null;
    for (final site in all) {
      if (site.id == id) return site;
    }
    return null;
  }

  static List<Site> byCategory(SiteCategory category) =>
      all.where((site) => site.category == category).toList(growable: false);
}
