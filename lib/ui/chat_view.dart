import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/quick_add_parser.dart';
import '../models/message.dart';
import '../models/space.dart';
import '../services/app_data.dart';
import '../services/settings_controller.dart';
import 'helpers.dart';

/// Chat grupe ili projekta, sa @spominjanjem članova.
class ChatView extends StatefulWidget {
  const ChatView({super.key, required this.space, this.projectId, this.projectName});

  final Space space;
  final String? projectId;
  final String? projectName;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  late final Stream<List<Message>> _stream = context
      .read<AppData>()
      .repo
      .streamMessages(widget.space.id, projectId: widget.projectId);
  final _ctrl = TextEditingController();
  String? _mentionQuery;

  String get _seenKey => widget.projectId == null ? widget.space.id : '${widget.space.id}/${widget.projectId}';

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onText);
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
    _ctrl.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length));
  }

  void _send() {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    final data = context.read<AppData>();
    final mentions = QuickAddParser.mentionedIds(text, widget.space.memberNames)
        .where((id) => id != data.uid)
        .toList();
    fire(
      context,
      () => data.repo.sendMessage(widget.space.id, data.uid, data.displayName, text,
          projectId: widget.projectId, projectName: widget.projectName, mentions: mentions),
    );
    _ctrl.clear();
    context.read<SettingsController>().markChatSeen(_seenKey);
  }

  @override
  Widget build(BuildContext context) {
    final data = context.read<AppData>();
    final cs = Theme.of(context).colorScheme;
    final q = _mentionQuery?.toLowerCase();
    final suggestions = q == null
        ? const <MapEntry<String, String>>[]
        : widget.space.memberNames.entries
            .where((e) => e.key != data.uid && e.value.toLowerCase().contains(q))
            .take(6)
            .toList();

    return Column(children: [
      Expanded(
        child: StreamBuilder<List<Message>>(
          stream: _stream,
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final msgs = snap.data!;
            if (msgs.isEmpty) {
              return EmptyState(icon: Icons.forum_outlined, text: context.tr('chatEmpty'));
            }
            return ListView.builder(
              reverse: true,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              itemCount: msgs.length,
              itemBuilder: (context, i) {
                final m = msgs[i];
                final older = i + 1 < msgs.length ? msgs[i + 1] : null;
                final grouped = older != null && older.authorId == m.authorId;
                return _Bubble(
                  message: m,
                  mine: m.authorId == data.uid,
                  showName: !grouped,
                  mentionsMe: m.mentions.contains(data.uid),
                  onDelete: m.authorId == data.uid || widget.space.canManage(data.uid)
                      ? () async {
                          if (await confirm(context, context.tr('deleteMessage'),
                                  okLabel: context.tr('delete'), danger: true) &&
                              context.mounted) {
                            fire(context,
                                () => data.repo.deleteMessage(widget.space.id, m.id, projectId: widget.projectId));
                          }
                        }
                      : null,
                );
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
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 8, 10),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _ctrl,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: context.tr('writeMessage'),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  enabledBorder:
                      OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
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
          ]),
        ),
      ),
    ]);
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.showName,
    required this.mentionsMe,
    this.onDelete,
  });

  final Message message;
  final bool mine;
  final bool showName;
  final bool mentionsMe;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final bg = mine ? cs.primary : (mentionsMe ? cs.tertiaryContainer : cs.surfaceContainer);
    final fg = mine ? cs.onPrimary : (mentionsMe ? cs.onTertiaryContainer : cs.onSurface);
    final at = message.createdAt;
    final bubble = GestureDetector(
      onLongPress: onDelete,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.72),
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 6),
            bottomRight: Radius.circular(mine ? 6 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message.text, style: tt.bodyMedium?.copyWith(color: fg)),
            if (at != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(formatTime(context, at),
                    style: tt.labelSmall?.copyWith(color: fg.withValues(alpha: 0.65), fontSize: 10)),
              ),
          ],
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(top: showName ? 10 : 2),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine)
            SizedBox(
              width: 34,
              child: showName ? MemberAvatar(name: message.authorName, radius: 14) : null,
            ),
          Flexible(
            child: Column(
              crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (showName && !mine)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 3),
                    child: Text(message.authorName, style: tt.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                bubble,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
