import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/project.dart';
import '../services/app_data.dart';
import '../ui/helpers.dart';
import 'project_screen.dart';

/// Osoba s kojom korisnik dijeli bar jedan projekat.
class Contact {
  Contact(this.uid, this.name);

  final String uid;
  final String name;
  final List<Project> groups = [];
}

/// Kontakti nastaju iz članstva u podijeljenim projektima; ne čuvaju se posebno.
List<Contact> contactsOf(AppData data) {
  final byId = <String, Contact>{};
  for (final g in data.sharedProjects) {
    for (final id in g.memberIds) {
      if (id == data.uid) continue;
      (byId[id] ??= Contact(id, g.nameOf(id))).groups.add(g);
    }
  }
  return byId.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

class ContactsScreen extends StatelessWidget {
  const ContactsScreen({super.key});

  static Future<void> _invite(BuildContext context) async {
    final data = context.read<AppData>();
    final groups = data.realProjects.where((g) => g.canManage(data.uid)).toList();
    if (groups.isEmpty) {
      showSnack(context, context.tr('inviteNeedsProject'));
      return;
    }
    final g = groups.length == 1 ? groups.first : await _pickGroup(context, groups);
    if (g == null || !context.mounted) return;
    try {
      final code = g.inviteCode ?? await data.repo.regenerateInviteCode(g, data.uid);
      if (context.mounted) await shareInvite(context, g, code);
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(context.lang, e));
    }
  }

  static Future<Project?> _pickGroup(BuildContext context, List<Project> groups) => showModalBottomSheet<Project>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(ctx.tr('pickGroup'), style: Theme.of(ctx).textTheme.titleLarge),
          ),
          for (final g in groups)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: ProjectBadge(project: g, size: 38),
              title: Text(g.name),
              subtitle: Text(ctx.tr('membersCount', {'n': '${g.memberIds.length}'})),
              onTap: () => Navigator.pop(ctx, g),
            ),
        ],
      ),
    ),
  );

  static Future<void> _addToGroup(BuildContext context, Contact c) async {
    final data = context.read<AppData>();
    final options = data.realProjects.where((g) => g.canManage(data.uid) && !g.memberIds.contains(c.uid)).toList();
    if (options.isEmpty) {
      showSnack(context, context.tr('noGroupToAdd'));
      return;
    }
    final g = await _pickGroup(context, options);
    if (g == null || !context.mounted) return;
    try {
      await data.repo.addMember(g.id, c.uid, c.name);
      if (context.mounted) showSnack(context, context.tr('addedToGroup', {'name': c.name, 'group': g.name}));
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(context.lang, e));
    }
  }

  static Future<void> _duo(BuildContext context, Contact c) async {
    final data = context.read<AppData>();
    final me = data.displayName.split(' ').first;
    final them = c.name.split(' ').first;
    try {
      final id = await data.repo.createProject(
        name: '$me & $them',
        emoji: '🤝',
        uid: data.uid,
        memberName: data.displayName,
      );
      await data.repo.addMember(id, c.uid, c.name);
      if (context.mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProjectScreen(projectId: id)));
      }
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(context.lang, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final contacts = contactsOf(data);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('contacts'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          IntroText(context.tr('contactsIntro')),
          AppCard(
            onTap: () => _invite(context),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: cs.primaryContainer,
                  child: Icon(Icons.share_rounded, color: cs.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.tr('inviteSomeone'), style: tt.titleMedium),
                      Text(context.tr('inviteSomeoneHint'), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (contacts.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: EmptyState(icon: Icons.people_alt_rounded, text: context.tr('contactsEmpty')),
            ),
          if (contacts.isNotEmpty) SectionHeader(context.tr('contacts'), count: contacts.length),
          for (final c in contacts)
            ListTile(
              contentPadding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
              leading: MemberAvatar(name: c.name, radius: 22),
              title: Text(c.name, style: tt.titleMedium),
              subtitle: Text(context.tr('sharedGroups', {'groups': c.groups.map((g) => g.name).join(', ')})),
              trailing: PopupMenuButton<String>(
                tooltip: context.tr('more'),
                onSelected: (v) => v == 'add' ? _addToGroup(context, c) : _duo(context, c),
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                    value: 'add',
                    child: ListTile(leading: const Icon(Icons.group_add_rounded), title: Text(ctx.tr('addToGroup'))),
                  ),
                  PopupMenuItem(
                    value: 'duo',
                    child: ListTile(leading: const Icon(Icons.people_rounded), title: Text(ctx.tr('duoSpace'))),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
