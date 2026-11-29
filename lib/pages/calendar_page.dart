import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../data/sites.dart';
import '../models/site.dart';
import '../services/calendar_service.dart';
import '../services/gallery_service.dart';
import '../theme/app_theme.dart';
import 'web_page.dart';

/// 校历：从教务处页面取出校历图片，在 App 内直接查看，支持缩放。
class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  static const String _indexUrl = CalendarService.indexUrl;

  bool _loadingEntries = true;
  bool _loadingImages = false;
  String? _error;
  List<CalendarEntry> _entries = <CalendarEntry>[];
  CalendarEntry? _selected;
  List<String> _images = <String>[];
  int _page = 0;
  bool _zoomed = false;
  int _loadToken = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  Future<void> _loadEntries() async {
    setState(() {
      _loadingEntries = true;
      _error = null;
    });

    final List<CalendarEntry> entries =
        await CalendarService.instance.loadEntries();
    if (!mounted) return;

    if (entries.isEmpty) {
      setState(() {
        _entries = <CalendarEntry>[];
        _loadingEntries = false;
        _error = '没有从教务处页面找到校历，可能是页面结构有变化';
      });
      return;
    }

    final CalendarEntry? selected = CalendarService.pickDefault(entries);
    setState(() {
      _entries = entries;
      _selected = selected;
      _loadingEntries = false;
    });
    if (selected != null) await _loadImages(selected);
  }

  Future<void> _reloadList() async {
    await CalendarService.instance.clearCache();
    if (!mounted) return;
    await _loadEntries();
  }

  Future<void> _loadImages(CalendarEntry entry) async {
    final int token = ++_loadToken;
    setState(() {
      _selected = entry;
      _images = <String>[];
      _page = 0;
      _zoomed = false;
      _loadingImages = true;
      _error = null;
    });

    final List<String> images =
        await CalendarService.instance.loadImages(entry);
    if (!mounted || token != _loadToken) return;

    setState(() {
      _images = images;
      _loadingImages = false;
      if (images.isEmpty) {
        _error = '这一期的校历没有找到图片，可以在网页中查看';
      }
    });
  }

  void _openInBrowser() {
    final Site site = Sites.byId('calendar')!;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WebPage(site: site, overrideUrl: _indexUrl),
      ),
    );
  }

  Future<void> _saveCurrent() async {
    if (_images.isEmpty) return;
    final int index = _page < 0
        ? 0
        : (_page >= _images.length ? _images.length - 1 : _page);
    await _saveImages(<String>[_images[index]]);
  }

  Future<void> _saveAll() async {
    if (_images.isEmpty) return;
    await _saveImages(_images);
  }

  Future<void> _saveImages(List<String> urls) async {
    if (_saving) return;
    setState(() => _saving = true);

    int saved = 0;
    String? failure;
    for (final String url in urls) {
      final bytes = await CalendarService.instance.downloadImage(url);
      if (bytes == null) continue;
      try {
        await GalleryService.saveImageBytes(
          bytes: bytes,
          name: 'njit-pocket-calendar-${DateTime.now().millisecondsSinceEpoch}',
        );
        saved++;
      } on PlatformException catch (error) {
        failure = error.message ?? '保存失败（${error.code}）';
        break;
      } catch (_) {
        // 单张失败不影响其余图片。
      }
    }

    if (!mounted) return;
    setState(() => _saving = false);
    if (saved > 0) {
      _toast('已保存 $saved 张到相册');
    } else {
      _toast(failure ?? '保存失败，请检查网络后重试');
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text(
              '校历',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (_selected != null)
              Text(
                _selected!.displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        actions: <Widget>[
          if (_saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          if (_images.isNotEmpty)
            PopupMenuButton<String>(
              tooltip: '保存',
              enabled: !_saving,
              icon: const Icon(Icons.download_rounded, size: 20),
              onSelected: (String value) {
                if (value == 'current') {
                  _saveCurrent();
                } else if (value == 'all') {
                  _saveAll();
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  value: 'current',
                  child: Text('保存当前图片到相册'),
                ),
                if (_images.length > 1)
                  const PopupMenuItem<String>(
                    value: 'all',
                    child: Text('保存全部图片到相册'),
                  ),
              ],
            ),
          IconButton(
            tooltip: '刷新',
            onPressed: _loadingEntries
                ? null
                : () {
                    if (_selected != null) {
                      _loadImages(_selected!);
                    } else {
                      _loadEntries();
                    }
                  },
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
          IconButton(
            tooltip: '在网页中查看',
            onPressed: _openInBrowser,
            icon: const Icon(Icons.open_in_browser_rounded, size: 20),
          ),
          PopupMenuButton<String>(
            tooltip: '更多',
            onSelected: (String value) {
              if (value == 'reload') _reloadList();
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'reload',
                child: Text('重新获取校历列表'),
              ),
            ],
          ),
        ],
      ),
      body: _buildBody(theme),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_loadingEntries) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            const SizedBox(height: 14),
            Text(
              '正在获取校历…',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: <Widget>[
        if (_entries.length > 1)
          SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              itemCount: _entries.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (BuildContext context, int index) {
                final CalendarEntry entry = _entries[index];
                final bool selected = entry.url == _selected?.url;
                return ChoiceChip(
                  label: Text(
                    entry.displayTitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  selected: selected,
                  showCheckmark: false,
                  onSelected: (_) => _loadImages(entry),
                );
              },
            ),
          ),
        Expanded(child: _buildContent(theme)),
      ],
    );
  }

  Widget _buildContent(ThemeData theme) {
    if (_loadingImages) {
      return const Center(
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
      );
    }

    if (_images.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 60, 28, 28),
        child: Column(
          children: <Widget>[
            Icon(
              Icons.broken_image_outlined,
              size: 46,
              color: theme.colorScheme.onSurfaceVariant.withOpacity(0.5),
            ),
            const SizedBox(height: 14),
            Text(
              _error ?? '没有找到校历图片',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _loadingEntries
                  ? null
                  : () {
                      if (_selected != null) {
                        _loadImages(_selected!);
                      } else {
                        _loadEntries();
                      }
                    },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('重新获取'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _openInBrowser,
              child: const Text('在网页中查看'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: <Widget>[
        Expanded(
          child: PageView.builder(
            physics: _zoomed
                ? const NeverScrollableScrollPhysics()
                : const PageScrollPhysics(),
            itemCount: _images.length,
            onPageChanged: (int index) => setState(() {
              _page = index;
              _zoomed = false;
            }),
            itemBuilder: (BuildContext context, int index) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: ColoredBox(
                    color: theme.colorScheme.surface,
                    child: _ZoomableImage(
                      key: ValueKey<String>(_images[index]),
                      url: _images[index],
                      onZoomChanged: (bool zoomed) {
                        if (mounted && zoomed != _zoomed) {
                          setState(() => _zoomed = zoomed);
                        }
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.zoom_in_rounded,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                '双指缩放 · 双击放大',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              if (_images.length > 1)
                Text(
                  '${_page + 1} / ${_images.length}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({
    super.key,
    required this.url,
    required this.onZoomChanged,
  });

  final String url;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage> {
  final TransformationController _controller = TransformationController();
  TapDownDetails? _doubleTapDetails;
  late Future<Uint8List?> _future;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _future = CalendarService.instance.loadImageBytes(widget.url);
    _controller.addListener(_handleTransform);
  }

  void _handleTransform() {
    final bool zoomed = _controller.value.getMaxScaleOnAxis() > 1.01;
    widget.onZoomChanged(zoomed);
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTransform);
    _controller.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    final Offset? position = _doubleTapDetails?.localPosition;
    if (_controller.value.getMaxScaleOnAxis() > 1.01) {
      _controller.value = Matrix4.identity();
      return;
    }
    if (position == null) return;
    const double scale = 2.5;
    final double x = -position.dx * (scale - 1);
    final double y = -position.dy * (scale - 1);
    _controller.value = Matrix4.identity()
      ..translate(x, y)
      ..scale(scale);
  }

  void _retry() {
    setState(() {
      _attempt++;
      _future = CalendarService.instance.loadImageBytes(
        widget.url,
        forceRefresh: true,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return GestureDetector(
      onDoubleTapDown: (TapDownDetails details) =>
          _doubleTapDetails = details,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _controller,
        minScale: 1,
        maxScale: 5,
        child: SizedBox.expand(
          child: FutureBuilder<Uint8List?>(
            key: ValueKey<int>(_attempt),
            future: _future,
            builder: (
              BuildContext context,
              AsyncSnapshot<Uint8List?> snapshot,
            ) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                );
              }
              final Uint8List? bytes = snapshot.data;
              if (bytes == null || bytes.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.broken_image_outlined,
                        size: 40,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '图片加载失败，请检查是否在校园网',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _retry,
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                );
              }
              return Image.memory(
                bytes,
                fit: BoxFit.contain,
                gaplessPlayback: true,
              );
            },
          ),
        ),
      ),
    );
  }
}
