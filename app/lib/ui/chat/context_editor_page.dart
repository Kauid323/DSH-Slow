import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/connection_state.dart';
import '../common/app_dialog.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';

/// Reviews the Host's current projected context. Edits append surface
/// replacements: the original session log remains intact and only future
/// requests see the rewritten or omitted text.
class ContextEditorPage extends ConsumerStatefulWidget {
  const ContextEditorPage({super.key, required this.sessionId});
  final String sessionId;

  @override
  ConsumerState<ContextEditorPage> createState() => _ContextEditorPageState();
}

class _ContextEditorPageState extends ConsumerState<ContextEditorPage> {
  List<Map<String, Object?>> _rows = const [];
  int _revision = 0;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final client = ref.read(activeConnectionProvider).value?.client;
    if (client == null) {
      setState(() { _loading = false; _error = '本机引擎尚未连接。'; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final result = await client.contextEditor({'sessionId': widget.sessionId, 'action': 'snapshot'});
      if (!mounted) return;
      setState(() {
        _revision = (result['revision'] as num?)?.toInt() ?? 0;
        _rows = [for (final row in (result['rows'] as List? ?? const [])) if (row is Map) Map<String, Object?>.from(row)];
        _loading = false;
      });
    } on Object catch (error) {
      if (mounted) setState(() { _loading = false; _error = '$error'; });
    }
  }

  Future<void> _apply(int seq, String action, {String? text}) async {
    final client = ref.read(activeConnectionProvider).value?.client;
    if (client == null || _busy) return;
    setState(() => _busy = true);
    try {
      await client.contextEditor({
        'sessionId': widget.sessionId, 'action': action, 'revision': _revision, 'seq': seq, 'text': ?text,
      });
      if (mounted) await _load();
    } on Object catch (error) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('$error')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(Map<String, Object?> row) async {
    var text = row['text'] as String? ?? '';
    final changed = await showAppDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('编辑下轮上下文'),
        content: SizedBox(
          width: 560,
          child: TextField(
            key: const ValueKey('context-edit-text'),
            controller: TextEditingController(text: text),
            autofocus: true,
            minLines: 6,
            maxLines: 14,
            decoration: const InputDecoration(hintText: '写入下一轮模型可见的内容'),
            onChanged: (value) => text = value,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('取消')),
          FilledButton(
            key: const ValueKey('context-edit-save'),
            onPressed: text.trim().isEmpty ? null : () => Navigator.pop(dialog, text),
            child: const Text('保存到后续上下文'),
          ),
        ],
      ),
    );
    if (changed != null && changed != row['text']) await _apply(row['seq'] as int, 'edit', text: changed);
  }

  Future<void> _exclude(Map<String, Object?> row) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('从后续上下文排除？'),
        content: const Text('原始聊天记录会保留，但之后发给模型的上下文不再包含这条内容。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('取消')),
          FilledButton(
            key: const ValueKey('context-exclude-confirm'),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('排除'),
          ),
        ],
      ),
    );
    if (ok == true) await _apply(row['seq'] as int, 'exclude');
  }

  String _role(Map<String, Object?> row) => switch (row['role']) {
    'user' => '用户', 'assistant' => '助手', 'tool' => '工具结果', 'system' => '系统提示',
    'developer' => '开发者', _ => '环境上下文',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppPage.list(
      title: '编辑上下文',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text('显示下一轮模型实际看到的历史。改写或排除只影响后续请求，原始聊天记录不变；当前支持手动编辑用户文字消息。',
              style: theme.textTheme.bodySmall?.copyWith(color: DshColors.of(context).textTertiary)),
        ),
        if (_loading) const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
        if (!_loading && _error != null) ListTile(
          leading: const Icon(AppIcons.error),
          title: const Text('无法读取上下文'),
          subtitle: Text(_error!),
          trailing: IconButton(onPressed: () => unawaited(_load()), icon: const Icon(AppIcons.refresh)),
        ),
        if (!_loading && _error == null && _rows.isEmpty)
          const ListTile(title: Text('当前上下文没有可见消息')),
        for (final row in _rows)
          ListTile(
            key: ValueKey('context-row-${row['seq']}'),
            enabled: !_busy,
            leading: Text('${row['index']}', style: theme.textTheme.labelSmall),
            title: Text(_role(row)),
            subtitle: Text(row['text'] as String? ?? '', maxLines: 5, overflow: TextOverflow.ellipsis),
            trailing: row['editable'] == true
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      key: ValueKey('context-edit-${row['seq']}'),
                      tooltip: '编辑',
                      icon: const Icon(AppIcons.edit, size: 20),
                      onPressed: _busy ? null : () => unawaited(_edit(row)),
                    ),
                    IconButton(
                      key: ValueKey('context-exclude-${row['seq']}'),
                      tooltip: '从后续上下文排除',
                      icon: const Icon(AppIcons.delete, size: 20),
                      onPressed: _busy ? null : () => unawaited(_exclude(row)),
                    ),
                  ])
                : null,
            onTap: row['editable'] == true && !_busy ? () => unawaited(_edit(row)) : null,
          ),
      ],
    );
  }
}
