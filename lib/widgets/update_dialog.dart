import 'package:flutter/material.dart';

import '../core/app_info.dart';
import '../services/launcher_service.dart';
import '../services/update_installer.dart';
import '../services/update_service.dart';

enum _UpdatePhase { checking, latest, update, choices, downloading }

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, this.includePrerelease = false});

  final bool includePrerelease;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  _UpdatePhase _phase = _UpdatePhase.checking;
  UpdateInfo? _info;
  String? _error;
  String? _installMessage;
  String? _downloadedPath;
  bool _testing = false;
  bool _downloading = false;
  int _received = 0;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _phase = _UpdatePhase.checking;
      _error = null;
      _info = null;
      _installMessage = null;
      _downloadedPath = null;
      _testing = false;
      _downloading = false;
      _received = 0;
      _total = 0;
    });

    final UpdateInfo? info = await UpdateService.instance.fetchLatest(
      includePrerelease: widget.includePrerelease,
    );
    if (!mounted) return;
    if (info == null) {
      setState(() {
        _phase = _UpdatePhase.checking;
        _error = '无法获取更新信息，请检查网络后重试';
      });
      return;
    }
    final bool newer = UpdateService.instance.isNewer(
      info.version,
      AppInfo.version,
    );
    setState(() {
      _info = info;
      _phase = newer ? _UpdatePhase.update : _UpdatePhase.latest;
    });
  }

  bool get _newer =>
      _info != null &&
      UpdateService.instance.isNewer(_info!.version, AppInfo.version);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('软件更新'),
      content: SizedBox(width: 430, child: _buildContent()),
      actions: _buildActions(),
    );
  }

  Widget _buildContent() {
    if (_error != null) {
      return Text(_error!, style: const TextStyle(height: 1.5));
    }
    if (_phase == _UpdatePhase.checking) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Text('正在检查版本…', style: TextStyle(fontSize: 12)),
          ],
        ),
      );
    }

    final UpdateInfo info = _info!;
    if (_phase == _UpdatePhase.downloading) {
      return _buildDownloading(info);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (_phase == _UpdatePhase.latest) ...<Widget>[
          const Row(
            children: <Widget>[
              Icon(
                Icons.check_circle_rounded,
                size: 22,
                color: Color(0xFF16A34A),
              ),
              SizedBox(width: 8),
              Text(
                '当前为最新版本',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${AppInfo.version} · ${AppInfo.channel}',
            style: const TextStyle(fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          const Text(
            '可以重新安装当前版本，修复安装或覆盖异常。',
            style: TextStyle(fontSize: 11, height: 1.5),
          ),
        ] else if (_phase == _UpdatePhase.update) ...<Widget>[
          Text(
            '发现新版本 ${info.version}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            '当前版本 ${AppInfo.version} → ${info.version}',
            style: const TextStyle(fontSize: 11.5),
          ),
          if (info.notes.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 140),
              child: SingleChildScrollView(
                child: Text(
                  info.notes,
                  style: const TextStyle(fontSize: 11, height: 1.55),
                ),
              ),
            ),
          ],
        ] else ...<Widget>[
          const Text(
            '请选择下载方式',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            _newer
                ? '升级到 ${info.version}'
                : '重新安装当前版本 ${info.version}',
            style: const TextStyle(fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          Text(
            '直接下载会先测试官方与镜像线路，自动选择最快线路；'
            '浏览器下载则交给系统浏览器。',
            style: TextStyle(
              fontSize: 10.5,
              height: 1.55,
              color: Colors.grey.shade600,
            ),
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
      ],
    );
  }

  Widget _buildDownloading(UpdateInfo info) {
    final double? value =
        _total > 0 ? (_received / _total).clamp(0, 1).toDouble() : null;
    final int percent = _total > 0 ? (_received * 100 ~/ _total) : 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          _testing ? '正在测试下载线路…' : '正在下载 ${info.version}…',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        if (_testing)
          const Text(
            '正在测试官方与镜像线路，完成后自动选择最快线路。',
            style: TextStyle(fontSize: 11, height: 1.5),
          )
        else ...<Widget>[
          LinearProgressIndicator(value: value),
          const SizedBox(height: 8),
          Text(
            _total > 0
                ? '$percent% · ${_formatBytes(_received)} / ${_formatBytes(_total)}'
                : '已下载 ${_formatBytes(_received)}',
            style: const TextStyle(fontSize: 11),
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
      ],
    );
  }

  List<Widget> _buildActions() {
    if (_error != null) {
      return <Widget>[
        TextButton(onPressed: _check, child: const Text('重试')),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('返回'),
        ),
      ];
    }
    if (_phase == _UpdatePhase.checking) {
      return <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('返回'),
        ),
      ];
    }
    if (_phase == _UpdatePhase.latest || _phase == _UpdatePhase.update) {
      return <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('返回'),
        ),
        FilledButton(
          onPressed: () => setState(() => _phase = _UpdatePhase.choices),
          child: Text(
            _phase == _UpdatePhase.latest ? '重新安装当前版本' : '升级',
          ),
        ),
      ];
    }
    if (_phase == _UpdatePhase.choices) {
      return <Widget>[
        TextButton(
          onPressed: () => setState(() {
            _phase = _newer ? _UpdatePhase.update : _UpdatePhase.latest;
          }),
          child: const Text('返回'),
        ),
        TextButton(
          onPressed: _browserDownload,
          child: const Text('浏览器下载'),
        ),
        FilledButton(
          onPressed: _directDownload,
          child: const Text('直接下载（测试）'),
        ),
      ];
    }
    if (_phase == _UpdatePhase.downloading) {
      return <Widget>[
        if (_downloadedPath != null && !_downloading)
          TextButton(
            onPressed: _install,
            child: const Text('再次安装'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ];
    }
    return <Widget>[
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('关闭'),
      ),
    ];
  }

  void _browserDownload() {
    final String? url = _info?.apkUrl;
    if (url == null || url.isEmpty) return;
    LauncherService.openExternal(url);
  }

  Future<void> _directDownload() async {
    final UpdateInfo? info = _info;
    if (info == null || info.apkUrl == null || info.apkUrl!.isEmpty) return;

    if (_downloadedPath != null) {
      await _install();
      return;
    }

    setState(() {
      _phase = _UpdatePhase.downloading;
      _testing = true;
      _downloading = true;
      _received = 0;
      _total = 0;
      _installMessage = null;
    });

    try {
      final List<MirrorResult> results =
          await UpdateService.instance.testMirrors(info.apkUrl!);
      String url = info.apkUrl!;
      for (final MirrorResult result in results) {
        if (result.available) {
          url = result.url;
          break;
        }
      }
      if (!mounted) return;
      setState(() => _testing = false);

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
        _testing = false;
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
        case 'missing':
          _downloadedPath = null;
          _installMessage = '安装包已被清理，请重新下载。';
          break;
        case 'permission':
          _installMessage =
              '请先在系统设置里允许「NJIT Pocket」安装应用，返回后点「再次安装」。';
          break;
        default:
          _installMessage = result.startsWith('failed:')
              ? '安装失败：${result.substring(7)}'
              : '无法调起系统安装器，请改用「浏览器下载」。';
      }
    });
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}
