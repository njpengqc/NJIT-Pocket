import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_info.dart';
import '../data/sites.dart';
import '../models/site.dart';
import '../services/portal_service.dart';
import '../services/weather_service.dart';
import '../state/auth_controller.dart';
import '../state/network_controller.dart';
import '../state/settings_controller.dart';
import '../state/weather_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/site_card.dart';
import 'calendar_page.dart';
import 'login_page.dart';
import 'notice_page.dart';
import 'settings_page.dart';
import 'vpn_page.dart';
import 'web_page.dart';
import 'wechat_guide_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.onOpenSettings});

  /// 在底部导航中切换到「我的」；为空时打开设置页。
  final VoidCallback? onOpenSettings;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    final String next = value.trim().toLowerCase();
    if (next == _query) return;
    setState(() => _query = next);
  }

  Future<void> _openSite(Site site) async {
    if (site.comingSoon) {
      showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: const Text('敬请期待'),
          content: Text('${site.name}功能正在准备中，后续版本开放。'),
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }

    context.read<SettingsController>().setLastSite(site.id);

    if (site.kind == SiteKind.calendar) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const CalendarPage()),
      );
      return;
    }

    if (site.kind == SiteKind.notice) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const NoticePage()),
      );
      return;
    }

    if (site.id == 'jwgl') {
      await _openJwgl(site);
      return;
    }

    if (site.id == 'repair') {
      await _openRepair(site);
      return;
    }

    if (site.id == 'vpn') {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const VpnPage()),
      );
      return;
    }

    Navigator.of(context).push(
      _route(
        site.requiresWeChat
            ? WeChatGuidePage(site: site)
            : WebPage(site: site),
      ),
    );
  }

  /// 校内直连；校外先从信息门户里取回 WebVPN 生成的地址。
  Future<void> _openJwgl(Site site) async {
    final NavigatorState navigator = Navigator.of(context);
    final NetworkController network = context.read<NetworkController>();
    final AuthController auth = context.read<AuthController>();
    final bool onCampus = network.onCampus;

    if (onCampus) {
      if (!auth.isIntranetLoggedIn) {
        final bool? loggedIn = await navigator.push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => const LoginPage(intranet: true, autoSubmit: true),
          ),
        );
        if (!mounted || loggedIn != true) return;
      }
      navigator.push(
        _route(
          WebPage(
            site: site,
            overrideUrl: PortalService.appShowUrlFor(
              true,
              PortalService.jwglAppId,
            ),
          ),
        ),
      );
      return;
    }

    if (!auth.isExternalLoggedIn) {
      final bool? loggedIn = await navigator.push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => const LoginPage(intranet: false, autoSubmit: true),
        ),
      );
      if (!mounted || loggedIn != true) return;
    }

    if (!mounted) return;
    final ({String? url, bool cancelled}) result =
        await _resolveWithDialog('教务');
    if (!mounted || result.cancelled) return;

    if (result.url == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('未能自动获取教务系统入口，已打开信息门户，请手动点击「教务系统」'),
        ),
      );
    }

    navigator.push(
      _route(
        WebPage(
          site: site,
          overrideUrl: result.url ?? PortalService.portalUrl,
        ),
      ),
    );
  }

  /// 显示一个可取消的"正在获取入口"对话框；返回 null 表示用户取消。
  Future<({String? url, bool cancelled})> _resolveWithDialog(
    String keyword,
  ) async {
    final BuildContext pageContext = context;
    bool cancelled = false;

    showDialog<void>(
      context: pageContext,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: <Widget>[
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
              const SizedBox(width: 14),
              Expanded(child: Text('正在获取$keyword入口…')),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                cancelled = true;
                Navigator.of(dialogContext).pop();
              },
              child: const Text('取消'),
            ),
          ],
        ),
      ),
    );

    String? resolved;
    try {
      resolved = keyword == '教务'
          ? await PortalService.instance.launchApp(PortalService.jwglAppId)
          : await PortalService.instance.resolveAppUrl(keyword);
    } finally {
      if (!cancelled && pageContext.mounted) {
        Navigator.of(pageContext, rootNavigator: true).pop();
      }
    }
    return (url: resolved, cancelled: cancelled);
  }

  PageRouteBuilder<void> _route(Widget page) {
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, Animation<double> animation, __, Widget child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        );
      },
    );
  }

  /// 智慧报修只依赖校内信息门户：未登录校内门户时先自动登录，再打开报修。
  Future<void> _openRepair(Site site) async {
    final NavigatorState navigator = Navigator.of(context);
    final AuthController auth = context.read<AuthController>();

    if (!auth.isIntranetLoggedIn) {
      final bool? ok = await navigator.push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => const LoginPage(intranet: true, autoSubmit: true),
        ),
      );
      if (!mounted || ok != true) return;
    }

    navigator.push(_route(WebPage(site: site)));
  }

  Future<void> _openLogin() async {
    final bool intranet = context.read<NetworkController>().onCampus;
    final bool? ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => LoginPage(intranet: intranet),
      ),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('信息门户已登录')),
      );
    }
  }

  void _toggleFavorite(Site site) {
    final SettingsController settings = context.read<SettingsController>();
    final bool wasFavorite = settings.isFavorite(site.id);
    settings.toggleFavorite(site.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(wasFavorite ? '已取消置顶「${site.name}」' : '已置顶「${site.name}」'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  bool _matches(Site site) {
    if (_query.isEmpty) return true;
    return site.name.toLowerCase().contains(_query) ||
        site.summary.toLowerCase().contains(_query) ||
        site.hostLabel.toLowerCase().contains(_query);
  }

  @override
  Widget build(BuildContext context) {
    final SettingsController settings = context.watch<SettingsController>();

    final List<Site> favorites =
        Sites.all.where((Site s) => settings.isFavorite(s.id) && _matches(s)).toList();
    final Site? lastSite = Sites.byId(settings.lastSiteId);
    final List<Site> matches =
        Sites.all.where(_matches).toList(growable: false);

    final List<Widget> sections = <Widget>[];

    if (_query.isEmpty && lastSite != null) {
      sections.addAll(<Widget>[
        const SizedBox(height: 20),
        _RecentCard(site: lastSite, onTap: () => _openSite(lastSite)),
      ]);
    }

    if (favorites.isNotEmpty) {
      sections.addAll(_buildSection('我的置顶', Icons.star_rounded, favorites, settings));
    }

    for (final SiteCategory category in SiteCategory.values) {
      final List<Site> sites = matches
          .where((Site site) => site.category == category)
          .toList(growable: false);
      if (sites.isEmpty) continue;
      sections.addAll(_buildSection(category.label, category.icon, sites, settings));
    }

    if (matches.isEmpty) {
      sections.add(_buildEmptyState());
    }

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => context.read<NetworkController>().refresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: _Header(
                searchController: _searchController,
                query: _query,
                onQueryChanged: _onQueryChanged,
                onOpenSettings: widget.onOpenSettings ??
                    () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsPage(),
                        ),
                      );
                    },
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              sliver: SliverList(
                delegate: SliverChildListDelegate(<Widget>[
                  ...sections,
                  const SizedBox(height: 26),
                  const _Footer(),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSection(
    String title,
    IconData icon,
    List<Site> sites,
    SettingsController settings,
  ) {
    final ThemeData theme = Theme.of(context);
    return <Widget>[
      Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 12),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 17, color: theme.colorScheme.primary),
            const SizedBox(width: 7),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${sites.length} 个入口',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
      LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          const double gap = 12;
          final double width = (constraints.maxWidth - gap) / 2;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: <Widget>[
              for (final Site site in sites)
                SizedBox(
                  width: width,
                  child: SiteCard(
                    site: site,
                    favorite: settings.isFavorite(site.id),
                    onTap: () => _openSite(site),
                    onToggleFavorite: () => _toggleFavorite(site),
                  ),
                ),
            ],
          );
        },
      ),
    ];
  }

  Widget _buildEmptyState() {
    final ThemeData theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 32),
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 22),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.search_off_rounded,
            size: 34,
            color: theme.colorScheme.onSurfaceVariant.withOpacity(0.5),
          ),
          const SizedBox(height: 10),
          Text(
            '没有找到相关入口',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '试试「校历」「报修」「门户」这些关键词',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.searchController,
    required this.query,
    required this.onQueryChanged,
    required this.onOpenSettings,
  });

  final TextEditingController searchController;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onOpenSettings;

  String get _todayLabel {
    final DateTime now = DateTime.now();
    const List<String> weekdays = <String>[
      '周一',
      '周二',
      '周三',
      '周四',
      '周五',
      '周六',
      '周日',
    ];
    return '${now.month}月${now.day}日 · ${weekdays[now.weekday - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: AppTheme.brandNavy,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Container(
        decoration: const BoxDecoration(
          gradient: AppTheme.headerGradient,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
        ),
        padding: EdgeInsets.only(top: MediaQuery.viewPaddingOf(context).top),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Image.asset(
                    'assets/branding/mark_white.png',
                    width: 36,
                    height: 36,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.school_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          AppInfo.name,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${AppInfo.school} · ${AppInfo.slogan}',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.72),
                            fontSize: 11,
                            letterSpacing: 0.1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _todayLabel,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.52),
                            fontSize: 10,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Text(
                greetingForNow(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                dateLineForNow(),
                style: TextStyle(
                  color: Colors.white.withOpacity(0.76),
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 16),
              const _NetworkPill(),
              const SizedBox(height: 16),
              TextField(
                controller: searchController,
                onChanged: onQueryChanged,
                textInputAction: TextInputAction.search,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                cursorColor: Colors.white,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '搜索入口，如「校历」「报修」',
                  hintStyle: TextStyle(
                    color: Colors.white.withOpacity(0.58),
                    fontSize: 13.5,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: Colors.white.withOpacity(0.7),
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            searchController.clear();
                            onQueryChanged('');
                          },
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: Colors.white.withOpacity(0.7),
                          ),
                        ),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.14),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: Colors.white.withOpacity(0.18),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: Colors.white.withOpacity(0.45),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NetworkPill extends StatelessWidget {
  const _NetworkPill();

  @override
  Widget build(BuildContext context) {
    final NetworkController network = context.watch<NetworkController>();
    final bool checking = network.status == CampusNetwork.checking;
    final Color dotColor;
    switch (network.status) {
      case CampusNetwork.intranet:
        dotColor = const Color(0xFF4ADE80);
        break;
      case CampusNetwork.extranet:
        dotColor = const Color(0xFFFBBF24);
        break;
      case CampusNetwork.offline:
        dotColor = const Color(0xFFF87171);
        break;
      case CampusNetwork.checking:
        dotColor = Colors.white70;
        break;
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: checking
              ? null
              : () => context.read<NetworkController>().refresh(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.13),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withOpacity(0.16)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (checking)
                  const SizedBox(
                    width: 9,
                    height: 9,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: Colors.white,
                    ),
                  )
                else
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 7),
                Text(
                  network.isManual
                      ? '${network.status.label} · 手动'
                      : network.status.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 5),
                Icon(
                  Icons.refresh_rounded,
                  size: 13,
                  color: Colors.white.withOpacity(0.7),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.site, required this.onTap});

  final Site site;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: AppTheme.cardColor(context),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderColor(context)),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: site.colors),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(site.icon, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '继续访问',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      site.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: theme.colorScheme.onSurfaceVariant.withOpacity(0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final WeatherController weather = context.watch<WeatherController>();
    final WeatherData? data = weather.data;

    return Material(
      color: AppTheme.cardColor(context),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onRefresh,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderColor(context)),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0xFF0EA5E9).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.wb_cloudy_rounded,
                  size: 19,
                  color: Color(0xFF0EA5E9),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (data == null)
                      Text(
                        weather.loading
                            ? '正在获取天气…'
                            : (weather.error ?? '天气暂时不可用，点击重试'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      )
                    else ...<Widget>[
                      Row(
                        children: <Widget>[
                          Text(
                            '${data.temperature.round()}°',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              height: 1,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            data.description,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              data.city,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 10.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (data.alerts.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Icon(
                              Icons.warning_amber_rounded,
                              size: 13,
                              color: Color(0xFFDC2626),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                data.alerts.first,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 10.5,
                                  color: const Color(0xFFDC2626),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (weather.loading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  Icons.refresh_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant.withOpacity(0.7),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AuthController auth = context.watch<AuthController>();
    final bool loggedIn = auth.isLoggedIn;
    final bool checking = !loggedIn &&
        (auth.status == AuthStatus.unknown || auth.status == AuthStatus.working);
    final Color accent = loggedIn
        ? const Color(0xFF0E7C66)
        : theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (Widget child, Animation<double> animation) {
          return FadeTransition(opacity: animation, child: child);
        },
        child: Row(
          key: ValueKey<String>('${checking}_$loggedIn'),
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: checking
                  ? SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accent,
                      ),
                    )
                  : Icon(
                      loggedIn
                          ? Icons.verified_user_rounded
                          : Icons.person_outline_rounded,
                      size: 18,
                      color: accent,
                    ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    checking
                        ? '正在确认登录状态'
                        : loggedIn
                            ? '信息门户已登录'
                            : '登录信息门户',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    checking
                        ? '正在检查本地登录信息，请稍候'
                        : loggedIn
                            ? '${auth.username?.isNotEmpty == true ? auth.username : '账号'} · 门户与教务免二次登录'
                            : '一次登录，门户与教务通用',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (checking)
              const SizedBox(width: 12)
            else if (loggedIn)
              TextButton(
                onPressed: () => context.read<AuthController>().logout(),
                child: const Text('退出', style: TextStyle(fontSize: 12)),
              )
            else
              FilledButton.tonal(
                onPressed: onLogin,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: const Text('登录', style: TextStyle(fontSize: 12.5)),
              ),
          ],
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      children: <Widget>[
        TextButton.icon(
          onPressed: () => _showWechatHelp(context),
          icon: Icon(
            Icons.help_outline_rounded,
            size: 15,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          label: Text(
            '为什么有些页面要去微信打开？',
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '非官方客户端 · 页面来自学校官方系统',
          style: TextStyle(
            fontSize: 10.5,
            color: theme.colorScheme.onSurfaceVariant.withOpacity(0.75),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'v${AppInfo.version} (${AppInfo.channel})',
          style: TextStyle(
            fontSize: 10,
            color: theme.colorScheme.onSurfaceVariant.withOpacity(0.55),
          ),
        ),
      ],
    );
  }

  void _showWechatHelp(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('微信专属页面'),
        content: const Text(AppInfo.wechatHint),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }
}

/// 按当前时间返回问候语。
String greetingForNow() {
  final int hour = DateTime.now().hour;
  if (hour < 6) return '夜深了，注意休息';
  if (hour < 9) return '早上好';
  if (hour < 12) return '上午好';
  if (hour < 14) return '中午好';
  if (hour < 18) return '下午好';
  return '晚上好';
}

/// 返回形如「11月28日 周五」的日期文案。
String dateLineForNow() {
  const List<String> weekdays = <String>[
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ];
  final DateTime now = DateTime.now();
  return '${now.month}月${now.day}日 ${weekdays[now.weekday - 1]}';
}
