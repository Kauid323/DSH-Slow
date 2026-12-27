import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../state/ask_ai.dart' show guidePageAsset, guidePageReaderProvider;
import '../chat/render/markdown_body.dart';
import '../shell/page_frame.dart';

const _guides = <(String, String, String)>[
  ('01-chat', '对话与输入', 'Chat & composer'),
  ('02-models', '模型与供应商', 'Models & providers'),
  ('03-engine-hosts', '本机与远程主机', 'Engine & hosts'),
  ('04-phone-control', '手机操控', 'Phone control'),
  ('05-web', '网页界面', 'Web interface'),
  ('06-pets', '桌宠', 'Pets'),
  ('07-sharing', '分享与导出', 'Sharing & export'),
  ('08-plugins', '插件', 'Plugins'),
  ('09-appearance', '外观', 'Appearance'),
  ('10-settings', '设置', 'Settings'),
  ('11-faq', '常见问题', 'FAQ'),
  ('12-bots', 'DS Bot', 'DS Bot'),
  ('14-all-features', '全部功能', 'All features'),
  ('15-agents', '第三方 Agent', 'Third-party agents'),
  ('16-terminal', '终端', 'Terminal'),
  ('17-workspaces', '工作区文件', 'Workspace files'),
  ('18-schedules', '定时任务', 'Schedules'),
];

/// Bundled help opened directly from Settings. Reading the guide must never
/// create a conversation, request an API key or depend on an agent.
class GuideHelpPage extends ConsumerStatefulWidget {
  const GuideHelpPage({super.key});

  @override
  ConsumerState<GuideHelpPage> createState() => _GuideHelpPageState();
}

class _GuideHelpPageState extends ConsumerState<GuideHelpPage> {
  String _page = '01-chat';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final english = Localizations.localeOf(context).languageCode != 'zh';
    final asset = guidePageAsset(_page, english: english);
    final read = ref.read(guidePageReaderProvider);
    return AppPage(
      title: l10n.askAiHelpTitle,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: DropdownButtonFormField<String>(
              key: const ValueKey('guide-help-topic'),
              initialValue: _page,
              decoration: InputDecoration(labelText: l10n.searchKwHelp),
              items: [
                for (final (id, zh, en) in _guides)
                  DropdownMenuItem(value: id, child: Text(english ? en : zh)),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _page = value);
              },
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          sliver: FutureBuilder<String>(
            key: ValueKey(asset),
            future: read(asset),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return SliverToBoxAdapter(child: Text(l10n.commonFailedTryAgain));
              }
              final text = snapshot.data;
              if (text == null) {
                return const SliverToBoxAdapter(
                  child: Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
                );
              }
              return SliverToBoxAdapter(child: MarkdownBody(text: text, selectable: true));
            },
          ),
        ),
      ],
    );
  }
}
