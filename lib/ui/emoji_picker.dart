import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';

/// Emotikoni po grupama, bez dodatnog paketa.
const emojiGroups = <String, List<String>>{
  'emojiWork': [
    '📁',
    '📥',
    '💼',
    '📊',
    '📈',
    '🗂️',
    '📝',
    '📌',
    '📎',
    '🧾',
    '💡',
    '🎯',
    '🚀',
    '🛠️',
    '⚙️',
    '🔬',
    '🧪',
    '🧬',
    '💻',
    '📱',
  ],
  'emojiHome': [
    '🏠',
    '🛒',
    '🧹',
    '🧺',
    '🍳',
    '🪴',
    '🐶',
    '🐱',
    '👶',
    '🎁',
    '🛠',
    '🚗',
    '✈️',
    '🧳',
    '🏖️',
    '⛰️',
    '🎄',
    '🎂',
    '💊',
    '🩺',
  ],
  'emojiLife': [
    '❤️',
    '💪',
    '🏃',
    '🧘',
    '📚',
    '🎓',
    '🎨',
    '🎵',
    '🎮',
    '⚽',
    '🏀',
    '🚴',
    '🥗',
    '☕',
    '💧',
    '😴',
    '🙏',
    '🌱',
    '💰',
    '🧠',
  ],
  'emojiFaces': [
    '😀',
    '😄',
    '😂',
    '🥳',
    '😎',
    '🤓',
    '🤔',
    '😅',
    '😮',
    '😢',
    '😡',
    '🥰',
    '😇',
    '🤝',
    '👍',
    '👏',
    '🙌',
    '👀',
    '🔥',
    '✨',
  ],
  'emojiSigns': [
    '✅',
    '❗',
    '❓',
    '⭐',
    '🟢',
    '🟡',
    '🔴',
    '🔵',
    '🟣',
    '⚫',
    '⏰',
    '📅',
    '🔔',
    '🏁',
    '🚩',
    '💬',
    '🔒',
    '🔑',
    '♻️',
    '🎉',
  ],
};

List<String> get allEmoji => [for (final g in emojiGroups.values) ...g];

/// Otvara izbor emotikona; vraća izabrani ili prazan tekst za "bez emotikona".
Future<String?> pickEmoji(BuildContext context, {String? current, bool allowNone = true}) {
  return showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          if (allowNone)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.pop(ctx, ''),
                icon: const Icon(Icons.block_rounded),
                label: Text(ctx.tr('noEmoji')),
              ),
            ),
          for (final e in emojiGroups.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
              child: Text(ctx.tr(e.key), style: Theme.of(ctx).textTheme.labelLarge),
            ),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final emoji in e.value)
                  _EmojiCell(emoji: emoji, selected: emoji == current, onTap: () => Navigator.pop(ctx, emoji)),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

class _EmojiCell extends StatelessWidget {
  const _EmojiCell({required this.emoji, required this.selected, required this.onTap});

  final String emoji;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? cs.primaryContainer : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(emoji, style: const TextStyle(fontSize: 26)),
      ),
    );
  }
}
