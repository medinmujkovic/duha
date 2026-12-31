import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/quick_add_parser.dart';
import '../models/message.dart';
import '../models/project.dart';
import '../services/app_data.dart';
import '../services/settings_controller.dart';
import 'emoji_picker.dart';
import 'helpers.dart';

/// Chat podijeljenog projekta, sa @spominjanjem članova.
class ChatView extends StatefulWidget {
  const ChatView({super.key, required this.project});

  final Project project;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  late final Stream<List<Message>> _stream = context.read<AppData>().repo.streamMessages(widget.project.id);
  final _ctrl = TextEditingController();
  String? _mentionQuery;
  Message? _replyTo;

  /// Kad je chat zadnji put otvoren; poruke poslije toga su označene kao nove.
  late final DateTime _seenAt = context.read<SettingsController>().chatSeen(_seenKey);

  static const reactions = ['👍', '✅', '❤️', '😂', '🙏', '👀'];

  String get _seenKey => widget.project.id;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onText);
    _seenAt;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<SettingsController>().markChatSeen(_seenKey);
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onText() {
    final text = _ctrl.text;
    final m = RegExp(r'(?:^|\s)@([\p{L}\p{N}_.]*)$', unicode: true).firstMatch(text);
    final q = m?.group(1);
    if (q != _mentionQuery) setState(() => _mentionQuery = q);
  }

  void _insertMention(String name) {
    final handle = name.trim().split(RegExp(r'\s+')).first;
    final text = _ctrl.text;
    final i = text.lastIndexOf('@');
    final next = '${text.substring(0, i)}@$handle ';
    _ctrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  void _send() {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    final data = context.read<AppData>();
    final mentions = QuickAddParser.mentionedIds(
      text,
      widget.project.memberNames,
    ).where((id) => id != data.uid).toList();
    fire(
      context,
      () => data.repo.sendMessage(
        widget.project.id,
        data.uid,
        data.displayName,
        text,
        projectName: widget.project.name,
        mentions: mentions,
        replyTo: _replyTo,
      ),
    );
    _ctrl.clear();
    setState(() => _replyTo = null);
    context.read<SettingsController>().markChatSeen(_seenKey);
  }

  void _react(Message m, String emoji) {
    final data = context.read<AppData>();
    HapticFeedback.selectionClick();
    fire(context, () => data.repo.toggleReaction(widget.project.id, m, emoji, data.uid));
  }

  /// Ubacuje emotikon na mjesto kursora.
  Future<void> _insertEmoji() async {
    final e = await pickEmoji(context, allowNone: false);
    if (e == null || e.isEmpty || !mounted) return;
    final sel = _ctrl.selection;
    final text = _ctrl.text;
    final at = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    _ctrl.value = TextEditingValue(
      text: text.replaceRange(at, end, e),
      selection: TextSelection.collapsed(offset: at + e.length),
    );
  }

  Future<void> _actions(Message m) async {
    final data = context.read<AppData>();
    final canDelete = m.authorId == data.uid || widget.project.canManage(data.uid);
    HapticFeedback.mediumImpact();
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final e in reactions)
                    InkResponse(
                      radius: 28,
                      onTap: () => Navigator.pop(ctx, 'r:$e'),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(e, style: const TextStyle(fontSize: 28)),
                      ),
                    ),
                  IconButton.filledTonal(
                    tooltip: ctx.tr('moreEmoji'),
                    onPressed: () => Navigator.pop(ctx, 'more'),
                    icon: const Icon(Icons.add_reaction_outlined),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.reply_rounded),
              title: Text(ctx.tr('reply')),
              onTap: () => Navigator.pop(ctx, 'reply'),
            ),
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: Text(ctx.tr('copy')),
              onTap: () => Navigator.pop(ctx, 'copy'),
            ),
            if (canDelete)
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, color: Theme.of(ctx).colorScheme.error),
                title: Text(ctx.tr('delete'), style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice.startsWith('r:')) {
      _react(m, choice.substring(2));
    } else if (choice == 'more') {
      final e = await pickEmoji(context, allowNone: false);
      if (e != null && e.isNotEmpty && mounted) _react(m, e);
    } else if (choice == 'reply') {
      setState(() => _replyTo = m);
    } else if (choice == 'copy') {
      await Clipboard.setData(ClipboardData(text: m.text));
      if (mounted) showSnack(context, context.tr('copied'));
    } else if (choice == 'delete') {
      if (await confirm(context, context.tr('deleteMessage'), okLabel: context.tr('delete'), danger: true) && mounted) {
        fire(context, () => data.repo.deleteMessage(widget.project.id, m.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.read<AppData>();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final q = _mentionQuery?.toLowerCase();
    final suggestions = q == null
        ? const <MapEntry<String, String>>[]
        : widget.project.memberNames.entries
              .where((e) => e.key != data.uid && e.value.toLowerCase().contains(q))
              .take(6)
              .toList();

    return Column(
      children: [
        Expanded(
          child: StreamBuilder<List<Message>>(
            stream: _stream,
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final msgs = snap.data!;
              if (msgs.isEmpty) {
                return EmptyState(icon: Icons.forum_outlined, text: context.tr('chatEmpty'));
              }
              // Broj novih poruka drugih članova od zadnjeg otvaranja.
              var fresh = 0;
              while (fresh < msgs.length &&
                  (msgs[fresh].createdAt?.isAfter(_seenAt) ?? false) &&
                  msgs[fresh].authorId != data.uid) {
                fresh++;
              }
              return ListView.builder(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                itemCount: msgs.length,
                itemBuilder: (context, i) {
                  final m = msgs[i];
                  final older = i + 1 < msgs.length ? msgs[i + 1] : null;
                  final grouped = older != null && older.authorId == m.authorId && i + 1 != fresh;
                  final bubble = _Bubble(
                    message: m,
                    mine: m.authorId == data.uid,
                    uid: data.uid,
                    showName: !grouped,
                    mentionsMe: m.mentions.contains(data.uid),
                    onLongPress: () => _actions(m),
                    onReact: (e) => _react(m, e),
                    onSwipeReply: () {
                      HapticFeedback.selectionClick();
                      setState(() => _replyTo = m);
                    },
                  );
                  if (fresh > 0 && i == fresh - 1) {
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Expanded(child: Divider(color: cs.primary.withValues(alpha: 0.5))),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                child: Text(
                                  context.tr('newMessagesN', {'n': '$fresh'}),
                                  style: tt.labelMedium?.copyWith(color: cs.primary),
                                ),
                              ),
                              Expanded(child: Divider(color: cs.primary.withValues(alpha: 0.5))),
                            ],
                          ),
                        ),
                        bubble,
                      ],
                    );
                  }
                  return bubble;
                },
              );
            },
          ),
        ),
        if (suggestions.isNotEmpty)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final e in suggestions)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: MemberAvatar(name: e.value, radius: 11),
                      label: Text(e.value),
                      onPressed: () => _insertMention(e.value),
                    ),
                  ),
              ],
            ),
          ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: _replyTo == null
              ? const SizedBox(width: double.infinity)
              : Container(
                  margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                  padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainer,
                    borderRadius: BorderRadius.circular(14),
                    border: Border(left: BorderSide(color: cs.primary, width: 3)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr('replyingTo', {'name': _replyTo!.authorName}),
                              style: tt.labelMedium?.copyWith(color: cs.primary),
                            ),
                            Text(_replyTo!.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodySmall),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('cancel'),
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() => _replyTo = null),
                      ),
                    ],
                  ),
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 8, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    minLines: 1,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: context.tr('writeMessage'),
                      prefixIcon: IconButton(
                        tooltip: context.tr('chooseEmoji'),
                        icon: const Icon(Icons.emoji_emotions_outlined),
                        onPressed: _insertEmoji,
                      ),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  tooltip: context.tr('send'),
                  onPressed: _send,
                  icon: const Icon(Icons.send_rounded),
                  style: IconButton.styleFrom(backgroundColor: cs.primary),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatefulWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.uid,
    required this.showName,
    required this.mentionsMe,
    required this.onLongPress,
    required this.onReact,
    required this.onSwipeReply,
  });

  final Message message;
  final bool mine;
  final String uid;
  final bool showName;
  final bool mentionsMe;
  final VoidCallback onLongPress;
  final ValueChanged<String> onReact;
  final VoidCallback onSwipeReply;

  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> {
  /// Povlačenje poruke udesno = odgovor (kao u Viberu i WhatsAppu).
  double _drag = 0;

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final mine = widget.mine;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final bg = mine ? cs.primary : (widget.mentionsMe ? cs.secondaryContainer : cs.surfaceContainer);
    final fg = mine ? cs.onPrimary : cs.onSurface;
    final at = message.createdAt;
    final bubble = GestureDetector(
      onLongPress: widget.onLongPress,
      onDoubleTap: () => widget.onReact('👍'),
      onHorizontalDragUpdate: (d) => setState(() => _drag = (_drag + d.delta.dx).clamp(0.0, 80.0)),
      onHorizontalDragEnd: (_) {
        if (_drag > 56) widget.onSwipeReply();
        setState(() => _drag = 0);
      },
      child: AnimatedContainer(
        duration: Duration(milliseconds: _drag == 0 ? 200 : 0),
        transform: Matrix4.translationValues(_drag, 0, 0),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.74),
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(mine ? 20 : 6),
            bottomRight: Radius.circular(mine ? 6 : 20),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.replyToText != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border(left: BorderSide(color: fg.withValues(alpha: 0.6), width: 3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message.replyToAuthor ?? '',
                      style: tt.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      message.replyToText!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tt.bodySmall?.copyWith(color: fg.withValues(alpha: 0.8)),
                    ),
                  ],
                ),
              ),
            Text(message.text, style: tt.bodyMedium?.copyWith(color: fg)),
            if (at != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  formatTime(context, at),
                  style: tt.labelSmall?.copyWith(color: fg.withValues(alpha: 0.65), fontSize: 10),
                ),
              ),
          ],
        ),
      ),
    );
    final reactions = message.reactions.entries.where((e) => e.value.isNotEmpty).toList();
    return Padding(
      padding: EdgeInsets.only(top: widget.showName ? 10 : 2),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine)
            SizedBox(width: 34, child: widget.showName ? MemberAvatar(name: message.authorName, radius: 14) : null),
          Flexible(
            child: Column(
              crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (widget.showName && !mine)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 3),
                    child: Text(message.authorName, style: tt.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                bubble,
                if (reactions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final e in reactions)
                          _ReactionChip(
                            emoji: e.key,
                            count: e.value.length,
                            mine: e.value.contains(widget.uid),
                            onTap: () => widget.onReact(e.key),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({required this.emoji, required this.count, required this.mine, required this.onTap});

  final String emoji;
  final int count;
  final bool mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: mine ? cs.primaryContainer : cs.surfaceContainer,
      shape: StadiumBorder(side: BorderSide(color: mine ? cs.primary : Colors.transparent)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Text('$emoji $count', style: Theme.of(context).textTheme.labelMedium),
        ),
      ),
    );
  }
}
