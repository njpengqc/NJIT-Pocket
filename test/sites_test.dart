import 'package:flutter_test/flutter_test.dart';
import 'package:njit_pocket/data/sites.dart';
import 'package:njit_pocket/models/site.dart';

void main() {
  test('所有入口都有合法地址和唯一 id', () {
    expect(Sites.all, isNotEmpty);
    final Set<String> ids = <String>{};
    for (final Site site in Sites.all) {
      expect(ids.add(site.id), isTrue, reason: '入口 id 重复：${site.id}');
      expect(site.name, isNotEmpty);
      expect(site.summary, isNotEmpty);
      final Uri? uri = Uri.tryParse(site.primaryUrl);
      expect(uri, isNotNull, reason: '${site.id} 地址无法解析');
      expect(uri!.hasScheme, isTrue, reason: '${site.id} 缺少协议');
      expect(uri.host, isNotEmpty, reason: '${site.id} 缺少域名');
      expect(<String>['http', 'https'], contains(uri.scheme));
    }
  });

  test('信息门户按网络环境选择内外网地址', () {
    final Site portal = Sites.byId('ehall')!;
    expect(portal.hasDualUrl, isTrue);
    expect(portal.resolveUrl(onCampus: true), 'http://ehall.njit.edu.cn');
    expect(portal.resolveUrl(onCampus: false), 'https://ehallsdp.njit.edu.cn');
    expect(
      portal.alternateUrl('http://ehall.njit.edu.cn'),
      'https://ehallsdp.njit.edu.cn',
    );
    expect(
      portal.alternateUrl('https://ehallsdp.njit.edu.cn'),
      'http://ehall.njit.edu.cn',
    );
  });

  test('微信专属入口已正确标记', () {
    for (final String id in <String>['ecard', 'message', 'sports']) {
      expect(Sites.byId(id)!.requiresWeChat, isTrue, reason: '$id 应标记微信专属');
    }
    expect(Sites.byId('calendar')!.requiresWeChat, isFalse);
  });

  test('校历使用图片查看器，学习通通知使用原生页面，其余入口走内置浏览器', () {
    expect(Sites.byId('calendar')!.kind, SiteKind.calendar);
    expect(Sites.byId('xxt')!.kind, SiteKind.notice);
    for (final Site site in Sites.all) {
      if (site.id == 'calendar' || site.id == 'xxt') continue;
      expect(site.kind, SiteKind.web, reason: '${site.id} 应为网页入口');
    }
  });
}
