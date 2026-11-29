import 'package:flutter/material.dart';

import '../core/app_info.dart';
import '../services/launcher_service.dart';
import '../services/update_installer.dart';
import '../services/update_service.dart';

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, this.includePrerelease = false});

  final bool includePrerelease;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _loading = true;
  String? _error;
  UpdateInfo? _info;
  bool _upToDate = false;
  bool _preview = false;
  List<MirrorResult> _mirrors = <MirrorResult>[];
  int _selected = 0;

  bool _downloading = false;
  int _received = 0;
  int _total = 0;
  String? _downloadedPath;
  String? _installMessage;

  @override
  void initState() {
    super.initState();
    _preview = widget.includePrerelease;
    _run();
  }

  Future<void> _run() async {
    setState(() {
      _loading = true;
      _error = null;
      _upToDate = false;
      _mirrors = <MirrorResult>[];
      _downloading = false;
      _downloadedPath = null;
      _installMessage = null;
      _received = 0;
      _total = 0;
    });

    final UpdateInfo? info = await UpdateService.instance.fetchLatest(
      includePrerelease: _preview,
    );
    if (!mounted) return;
    if (info == null) {
      setState(() {
        _loading = false;
        _error = _preview
            ? '暂时无法获取预览版信息，请检查网络后重试'
            : '暂时没有正式版发布，可切换到预览版查看';
      });
      return;
    }

    List<MirrorResult> mirrors = <MirrorResult>[];
    if (info.apkUrl != null && info.apkUrl!.isNotEmpty) {
      mirrors = await UpdateService.instance.testMirrors(info.apkUrl!);
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _info = info;
      _upToDate = !UpdateService.instance.isNewer(
        info.version,
        AppInfo.version,
      );
      _mirrors = mirrors;
      _selected = mirrors.indexWhere((MirrorResult m) => m.available);
      if (_selected < 0) _selected = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool hasApk = _info?.apkUrl != null && _info!.apkUrl!.isNotEmpty;
    return AlertDialog(
      title: const Text('软件更新'),
      content: SizedBox(
        width: 440,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 12),
                    Text('正在检查更新…', style: TextStyle(fontSize: 12)),
                  ],
                ),
              )
            : _error != null
                ? Text(_error!, style: const TextStyle(height: 1.5))
                : _downloading
                    ? _buildDownloading()
                    : _buildUpdateContent(),
      ),
      actions: <Widget>[
        if (_error != null)
          TextButton(onPressed: _run, child: const Text('重试')),
        if (!_loading && _error == null && hasApk) ...<Widget>[
          TextButton(
            onPressed: _downloading ? null : _openBrowser,
            child: const Text('浏览器下载'),
          ),
          FilledButton(
            onPressed: _downloading ? null : _start,
            child: Text(_actionLabel()),
          ),
        ],
        if (!_loading && _error == null && !hasApk)
          FilledButton(
            onPressed: () {
              final String url = _info?.pageUrl ?? '';
              if (url.isNotEmpty) LauncherService.openExternal(url);
            },
            child: const Text('打开发布页'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('稍后'),
        ),
      ],
    );
  }

  String _actionLabel() {
    if (_downloadedPath != null) return '继续安装';
    final UpdateInfo? info = _info;
    if (info != null &&
        UpdateService.instance.isNewer(info.version, AppInfo.version)) {
      return '升级到 ${info.version}';
    }
    return '重新安装最新版本';
  }

  Widget _buildDownloading() {
    final double? value =
        _total > 0 ? (_received / _total).clamp(0, 1).toDouble() : null;
    final int percent = _total > 0 ? (_received * 100 ~/ _total) : 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '正在下载 ${AppInfo.version} 更新…',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        LinearProgressIndicator(value: value),
        const SizedBox(height: 8),
        Text(
          _total > 0
              ? '$percent% · ${_formatBytes(_received)} / ${_formatBytes(_total)}'
              : '已下载 ${_formatBytes(_received)}',
          style: const TextStyle(fontSize: 11),
        ),
        const SizedBox(height: 8),
        const Text(
          '下载完成后会自动打开系统安装界面。',
          style: TextStyle(fontSize: 10.5, height: 1.5),
        ),
      ],
    );
  }

  Widget _buildUpdateContent() {
    final UpdateInfo info = _info!;
    final bool newer = UpdateService.instance.isNewer(
      info.version,
      AppInfo.version,
    );
    final String channelLabel = info.isPrerelease ? '预览版' : '正式版';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SegmentedButton<bool>(
          segments: const <ButtonSegment<bool>>[
            ButtonSegment<bool>(value: false, label: Text('正式版')),
            ButtonSegment<bool>(value: true, label: Text('预览版')),
          ],
          selected: <bool>{_preview},
          showSelectedIcon: false,
          onSelectionChanged: (Set<bool> selection) {
            if (selection.isEmpty || selection.first == _preview) return;
            setState(() => _preview = selection.first);
            _run();
          },
        ),
        const SizedBox(height: 12),
        Text(
          newer
              ? '发现新版本 ${info.version}'
              : '当前已是最新版本',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          newer
              ? '当前版本 ${AppInfo.version} → 新版本 ${info.version}（$channelLabel）'
              : '当前版本 ${AppInfo.version} · ${AppInfo.channel}（$channelLabel ${info.version}）',
          style: const TextStyle(fontSize: 11),
        ),
        if (!newer) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            '如需修复安装或切换通道，可重新安装最新$channelLabel。',
            style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
          ),
        ],
        if (_installMessage != null) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _installMessage!,
              style: const TextStyle(fontSize: 11, height: 1.5),
            ),
          ),
        ],
        if (info.notes.trim().isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 100),
            child: SingleChildScrollView(
              child: Text(
                info.notes,
                style: const TextStyle(fontSize: 11, height: 1.5),
              ),
            ),
          ),
        ],
        if (_mirrors.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          const Text(
            '下载线路（已按延迟排序）',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          for (int i = 0; i < _mirrors.length; i++)
            RadioListTile<int>(
              value: i,
              groupValue: _selected,
              dense: true,
              contentPadding: EdgeInsets.zero,
              onChanged: _mirrors[i].available
                  ? (int? value) => setState(() => _selected = value ?? i)
                  : null,
              title: Text(
                _mirrors[i].name,
                style: const TextStyle(fontSize: 12),
              ),
              subtitle: Text(
                _mirrors[i].available
                    ? '延迟 ${_mirrors[i].latencyMs} ms'
                    : '不可用',
                style: const TextStyle(fontSize: 10),
              ),
            ),
        ],
        if (info.apkUrl != null) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            info.apkSize != null
                ? '安装包 ${_formatBytes(info.apkSize!)}，下载后需要允许安装未知应用。'
                : '下载后需要允许安装未知应用。',
            style: TextStyle(
              fontSize: 10,
              height: 1.5,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _start() async {
    if (_downloadedPath != null) {
      await _install();
      return;
    }
    final String? url = _selectedUrl();
    if (url == null) {
      setState(() => _installMessage = '没有可用的下载线路，请改用浏览器下载');
      return;
    }

    setState(() {
      _downloading = true;
      _received = 0;
      _total = 0;
      _installMessage = null;
    });

    try {
      final String path = await UpdateInstaller.download(
        url,
        onProgress: (int received, int total) {
          if (!mounted) return;
          setState(() {
            _received = received;
            _total = total;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadedPath = path;
      });
      await _install();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _installMessage = '下载失败：$error';
      });
    }
  }

  Future<void> _install() async {
    final String? path = _downloadedPath;
    if (path == null) return;
    final String result = await UpdateInstaller.install(path);
    if (!mounted) return;
    setState(() {
      switch (result) {
        case 'ok':
          _installMessage = '已打开系统安装界面，请按提示完成安装。';
          break;
        case 'permission':
          _installMessage =
              '请先允许 NJIT Pocket 安装应用，返回后点击「继续安装」。';
          break;
        case 'missing':
          _downloadedPath = null;
          _installMessage = '安装包已被清理，请重新下载。';
          break;
        default:
          _installMessage = '无法调起安装器，请改用「浏览器下载」。';
      }
    });
  }

  String? _selectedUrl() {
    if (_mirrors.isNotEmpty &&
        _selected >= 0 &&
        _selected < _mirrors.length &&
        _mirrors[_selected].available) {
      return _mirrors[_selected].url;
    }
    return _info?.apkUrl;
  }

  void _openBrowser() {
    final String? url = _selectedUrl();
    if (url == null || url.isEmpty) return;
    LauncherService.openExternal(url);
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}
