import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/app_info.dart';
import '../models/site.dart';
import '../services/launcher_service.dart';
import '../theme/app_theme.dart';
import 'web_page.dart';

/// 微信专属站点的降级引导页：
/// 用二维码 / 复制链接把页面带到微信里打开，避免直接白屏。
class WeChatGuidePage extends StatelessWidget {
  const WeChatGuidePage({super.key, required this.site});

  final Site site;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String link = site.primaryUrl;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          site.name,
          style: theme.textTheme.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: site.colors),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(site.icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      site.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      site.summary,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF07C160).withOpacity(0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFF07C160).withOpacity(0.22),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Icon(
                  Icons.chat_bubble_rounded,
                  size: 17,
                  color: Color(0xFF07C160),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '该站点使用微信网页授权登录，只能在微信 / 企业微信内打开。'
                    '下面提供了微信扫码与复制链接两种方式。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      height: 1.5,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            '用微信扫一扫',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.borderColor(context)),
              ),
              child: QrImageView(
                data: link,
                version: QrVersions.auto,
                size: 178,
                backgroundColor: Colors.white,
                padding: EdgeInsets.zero,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: AppTheme.brandNavy,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: AppTheme.brandNavy,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '手机扫码会直接在微信中打开；电脑上可用微信「扫一扫」把页面发到手机。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => LauncherService.copy(
                    context,
                    link,
                    message: '链接已复制，粘贴到微信中即可打开',
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('复制链接'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => WebPage(site: site),
                      ),
                    );
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('在应用内打开'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () async {
              final bool opened = await LauncherService.openExternal(link);
              if (!opened && context.mounted) {
                await LauncherService.copy(context, link);
              }
            },
            child: const Text('用系统浏览器打开'),
          ),
          const SizedBox(height: 18),
          Text(
            '注意',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            AppInfo.wechatHint,
            style: theme.textTheme.bodySmall?.copyWith(
              height: 1.6,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
