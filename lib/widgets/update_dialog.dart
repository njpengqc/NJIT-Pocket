import 'package:flutter/material.dart';

import '../core/app_info.dart';
import '../services/launcher_service.dart';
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
  List<MirrorResult> _mirrors = <MirrorResult>[];
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() {
      _loading = true;
      _error = null;
      _upToDate = false;
      _mirrors = <MirrorResult>[];
    });

    final UpdateInfo? info = await UpdateService.instance.fetchLatest(
      includePrerelease: widget.includePrerelease,
    );
    if (!mounted) return;
    if (info == null) {
      setState(() {
        _loading = false;
        _error = '无法获取更新信息，请检查网络后重试';
      });
      return;
    }

    if (!UpdateService.instance.isNewer(info.version, AppInfo.version)) {
      setState(() {
        _loading = false;
        _info = info;
        _upToDate = true;
      });
      return;
    }

    final String? target = info.apkUrl;
    List<MirrorResult> mirrors = <MirrorResult>[];
    if (target != null && target.isNotEmpty) {
      mirrors = await UpdateService.instance.testMirrors(target);
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _info = info;
      _mirrors = mirrors;
      _selected = mirrors.indexWhere((MirrorResult m) => m.available);
      if (_selected < 0) _selected = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('检查更新'),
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
                    Text('正在检查更新并测试镜像…', style: TextStyle(fontSize: 12)),
                  ],
                ),
              )
            : _error != null
                ? Text(_error!, style: const TextStyle(height: 1.5))
                : _upToDate
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Row(
                            children: <Widget>[
                              Icon(
                                Icons.check_circle_rounded,
                                size: 20,
                                color: Color(0xFF16A34A),
                              ),
                              SizedBox(width: 8),
                              Text('当前已是最新版本'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'v${AppInfo.version} (${AppInfo.channel})',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      )
                    : _buildUpdateContent(),
      ),
      actions: <Widget>[
        if (_error != null)
          TextButton(onPressed: _run, child: const Text('重试')),
        if (!_loading && !_upToDate && _error == null && _info?.apkUrl != null)
          FilledButton(
            onPressed: _download,
            child: const Text('下载更新'),
          ),
        if (!_loading && !_upToDate && _error == null && _info?.apkUrl == null)
          FilledButton(
            onPressed: () {
              final String url = _info?.pageUrl ?? '';
              if (url.isNotEmpty) LauncherService.openExternal(url);
            },
            child: const Text('打开发布页'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }

  Widget _buildUpdateContent() {
    final UpdateInfo info = _info!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '发现新版本 v${info.version}',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          '当前版本 v${AppInfo.version} (${AppInfo.channel})',
          style: const TextStyle(fontSize: 11),
        ),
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
          const SizedBox(height: 14),
          const Text(
            '下载镜像（已自动测速）',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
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
                    ? '${_mirrors[i].latencyMs} ms'
                    : '不可用',
                style: const TextStyle(fontSize: 10),
              ),
            ),
        ],
      ],
    );
  }

  void _download() {
    final UpdateInfo? info = _info;
    if (info == null) return;
    String? url;
    if (_mirrors.isNotEmpty && _selected >= 0) {
      url = _mirrors[_selected].available ? _mirrors[_selected].url : null;
    }
    url ??= info.apkUrl;
    if (url == null || url.isEmpty) return;
    LauncherService.openExternal(url);
  }
}
