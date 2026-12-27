import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../runtime/dsh_release.dart';
import '../../runtime/dsh_release_service.dart';

/// Downloads an official DSH archive or a user-pasted HTTPS archive. Native
/// installation is deliberately separate: a downloaded file is not marked as
/// installed until the platform verifies and commits it.
class DshDownloadPage extends ConsumerStatefulWidget {
  const DshDownloadPage({super.key});

  @override
  ConsumerState<DshDownloadPage> createState() => _DshDownloadPageState();
}

class _DshDownloadPageState extends ConsumerState<DshDownloadPage> {
  final _link = TextEditingController();
  DshReleaseSource _source = DshReleaseSource.npm;
  List<DshRelease> _releases = const [];
  DshRelease? _selected;
  bool _loading = true;
  bool _downloading = false;
  bool _cancel = false;
  String? _error;
  String? _savedPath;
  int _received = 0;
  int? _total;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _cancel = true;
    _link.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _savedPath = null;
    });
    try {
      final service = ref.read(dshReleaseServiceProvider);
      final releases = switch (_source) {
        DshReleaseSource.npm => await service.npmReleases(),
        DshReleaseSource.github => await service.githubReleases(),
        DshReleaseSource.link => const <DshRelease>[],
      };
      if (!mounted) return;
      setState(() {
        _releases = releases;
        _selected = releases.firstOrNull;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _releases = const [];
        _selected = null;
        _error = '$error';
      });
    }
  }

  Future<void> _download(DshRelease release) async {
    setState(() {
      _downloading = true;
      _cancel = false;
      _error = null;
      _savedPath = null;
      _received = 0;
      _total = release.size;
    });
    try {
      final directory = await getApplicationSupportDirectory();
      final file = await ref.read(dshReleaseServiceProvider).download(
            release,
            directory: Directory('${directory.path}/dsh-downloads'),
            cancelled: () => _cancel,
            onProgress: (received, total) {
              if (!mounted) return;
              setState(() {
                _received = received;
                _total = total;
              });
            },
          );
      if (!mounted) return;
      setState(() => _savedPath = file.path);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _downloadLink() async {
    try {
      final release = parseDshDownloadLink(_link.text);
      if (!mounted) return;
      setState(() {
        _releases = [release];
        _selected = release;
      });
      await _download(release);
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('DSH · 下载版本')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final (source, label) in [
                (DshReleaseSource.npm, 'DeepSeek 官方 npm'),
                (DshReleaseSource.github, 'GitHub Releases'),
                (DshReleaseSource.link, '粘贴链接'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _source == source,
                  onSelected: _downloading
                      ? null
                      : (_) {
                          setState(() => _source = source);
                          if (source != DshReleaseSource.link) unawaited(_load());
                        },
                ),
            ],
          ),
          const SizedBox(height: 20),
          if (_source == DshReleaseSource.link) ...[
            TextField(
              controller: _link,
              enabled: !_downloading,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'HTTPS 下载链接',
                hintText: 'https://…/dsh-0.3.0.tgz',
                helperText: '仅接受 HTTPS 的 .tgz、.tar.gz 或 .zip；安装前还会校验归档。',
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _downloading ? null : () => unawaited(_downloadLink()),
              icon: const Icon(Icons.download),
              label: const Text('校验链接并下载'),
            ),
          ] else if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_releases.isEmpty)
            Text('当前没有可下载的 DSH 归档。GitHub 发布若没有附带安装归档，不会用源码快照冒充可安装引擎。',
                style: theme.textTheme.bodyMedium)
          else ...[
            DropdownButtonFormField<DshRelease>(
              initialValue: _selected,
              decoration: const InputDecoration(labelText: 'DSH 版本'),
              items: [
                for (final release in _releases)
                  DropdownMenuItem(
                    value: release,
                    child: Text(release.version + (release.size == null ? '' : ' · ${_mb(release.size!)} MB')),
                  ),
              ],
              onChanged: _downloading ? null : (release) => setState(() => _selected = release),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _downloading || _selected == null ? null : () => unawaited(_download(_selected!)),
              icon: const Icon(Icons.download),
              label: Text(_downloading ? '下载中…' : '下载所选版本'),
            ),
          ],
          if (_downloading) ...[
            const SizedBox(height: 20),
            LinearProgressIndicator(value: _total == null || _total == 0 ? null : _received / _total!),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Text('${_mb(_received)}${_total == null ? '' : ' / ${_mb(_total!)}'} MB')),
                TextButton(onPressed: () => setState(() => _cancel = true), child: const Text('取消')),
              ],
            ),
          ],
          if (_savedPath case final path?) ...[
            const SizedBox(height: 20),
            SelectableText('已下载并校验：$path'),
            const SizedBox(height: 6),
            Text('此文件尚未安装为本地 DSH。安装与兼容校验需由各端安装器完成。', style: theme.textTheme.bodySmall),
          ],
          if (_error case final error?) ...[
            const SizedBox(height: 20),
            SelectableText('下载失败：$error', style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
    );
  }

  static String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
}
