import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../services/app_data.dart';
import '../ui/app_icons.dart';
import '../ui/emoji_picker.dart';
import '../ui/helpers.dart';

/// Oznake: svaka može dobiti svoju boju i emoji (lično podešavanje).
class TagsScreen extends StatelessWidget {
  const TagsScreen({super.key});

  Future<void> _edit(BuildContext context, String tag) async {
    final data = context.read<AppData>();
    final style = data.tagStyle(tag);
    var color = style?.color ?? 0;
    var emoji = style?.emoji ?? '';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('#$tag', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () async {
                    final e = await pickEmoji(ctx, current: emoji);
                    if (e != null) setState(() => emoji = e);
                  },
                  icon: emoji.isEmpty
                      ? const Icon(Icons.emoji_emotions_outlined)
                      : Text(emoji, style: const TextStyle(fontSize: 20)),
                  label: Text(ctx.tr('chooseEmoji')),
                ),
                const SizedBox(height: 16),
                ColorChoice(value: color, onChanged: (v) => setState(() => color = v)),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(ctx.tr('resetStyle')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('save'))),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
    if (ok == null || !context.mounted) return;
    fire(
      context,
      () => ok
          ? data.repo.setTagStyle(data.uid, tag, color: color, emoji: emoji)
          : data.repo.removeTagStyle(data.uid, tag),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final tags = data.allTags;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('tagsManage'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          IntroText(context.tr('tagsManageHint')),
          if (tags.isEmpty) EmptyState(icon: AppIcons.tag, text: context.tr('tagsEmpty')),
          for (final t in tags)
            Builder(
              builder: (context) {
                final s = data.tagStyle(t);
                final c = s == null || s.color == 0 ? cs.onSurfaceVariant : Color(s.color);
                final count = data.allOpenTasks.where((x) => x.tags.contains(t)).length;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
                  leading: CircleAvatar(
                    backgroundColor: c.withValues(alpha: 0.16),
                    child: s != null && s.emoji.isNotEmpty ? Text(s.emoji) : Icon(AppIcons.tag, color: c),
                  ),
                  title: Text(
                    t,
                    style: TextStyle(color: c, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(context.tr('openTasksCount', {'n': '$count'})),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _edit(context, t),
                );
              },
            ),
        ],
      ),
    );
  }
}
