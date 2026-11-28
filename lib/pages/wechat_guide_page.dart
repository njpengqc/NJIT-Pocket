import 'package:flutter/material.dart';

import '../core/app_info.dart';
import '../models/site.dart';
import '../services/launcher_service.dart';
import '../theme/app_theme.dart';
import 'web_page.dart';

/// 微信专属站点的引导页：通过微信分享 / 打开微信，让页面在微信内置浏览器中完成授权。
class WeChatGuidePage extends StatelessWidget {
  const WeChatGuidePage({super.key, required this.site});

  final Site site;

  Future<void> _shareToWeChat(BuildContext context, String link) async {
    final bool ok = await LauncherService.shareToWeChat(link);
    if (!context.mounted) return;
    if (!ok) {
      await LauncherService.shareText(link);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('未检测到微信，已打开系统分享面板')),
      );
    }
  }

  Future<void> _openWeChat(BuildContext context) async {
    final bool ok = await LauncherService.openWeChat();
    if (!context.mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('未检测到微信客户端')),
      );
    }
  }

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
                    '该服务使用微信网页授权登录，只能在微信内置浏览器中打开。'
                    '点击下方「发送到微信」，选择任意好友发送，然后在聊天中点击链接即可。',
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
          const SizedBox(height: 20),
          SizedBox(
            height: 46,
            child: FilledButton.icon(
              onPressed: () => _shareToWeChat(context, link),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('发送到微信'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 46,
            child: OutlinedButton.icon(
              onPressed: () => _openWeChat(context),
              icon: const Icon(Icons.chat_rounded, size: 18),
              label: const Text('打开微信'),
            ),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () => LauncherService.copy(
              context,
              link,
              message: '链接已复制，可在微信中粘贴发送',
            ),
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('复制链接'),
          ),
          const SizedBox(height: 16),
          Text(
            '使用步骤',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          _Step(index: 1, text: '点击「发送到微信」，选择好友或文件传输助手发送链接。'),
          _Step(index: 2, text: '回到微信聊天窗口，点击刚才的链接，页面会在微信内打开。'),
          _Step(index: 3, text: '按学校页面提示完成登录或授权，之后即可正常使用该服务。'),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => WebPage(site: site),
                ),
              );
            },
            icon: const Icon(Icons.open_in_browser_rounded, size: 16),
            label: const Text('仍然尝试在应用内打开'),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.cardColor(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Text(
              AppInfo.wechatHint,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                height: 1.6,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.index, required this.text});

  final int index;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Text(
              '$index',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                height: 1.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
