import 'package:flutter/material.dart';

import '../models/site.dart';
import '../theme/app_theme.dart';

/// 首页入口卡片。
class SiteCard extends StatelessWidget {
  const SiteCard({
    super.key,
    required this.site,
    required this.favorite,
    required this.onTap,
    required this.onToggleFavorite,
  });

  final Site site;
  final bool favorite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final List<Widget> badges = <Widget>[
      if (site.comingSoon)
        const _Tag(label: '待开放', color: Color(0xFF6B7280)),
      if (site.requiresWeChat && !site.comingSoon)
        const _Tag(label: '微信专属', color: Color(0xFF07C160)),
      if (site.viaPortal) _Tag(label: '需门户登录', color: scheme.primary),
      if (site.hasDualUrl) _Tag(label: '内外网自动', color: scheme.tertiary),
    ];

    return Material(
      color: AppTheme.cardColor(context),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onToggleFavorite,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.borderColor(context)),
          ),
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  _IconTile(site: site),
                  const Spacer(),
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      iconSize: 19,
                      visualDensity: VisualDensity.compact,
                      tooltip: favorite ? '取消置顶' : '置顶',
                      onPressed: onToggleFavorite,
                      icon: Icon(
                        favorite
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: favorite
                            ? const Color(0xFFF5A524)
                            : scheme.onSurfaceVariant.withOpacity(0.7),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                site.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                site.summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  height: 1.35,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (badges.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Wrap(spacing: 5, runSpacing: 5, children: badges),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.site});

  final Site site;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: site.colors,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: site.colors.last.withOpacity(0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(site.icon, color: Colors.white, size: 23),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: color,
          height: 1.1,
        ),
      ),
    );
  }
}
