import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/legal.dart';
import '../l10n/strings.dart';
import '../logic/rewards.dart';
import '../services/app_data.dart';
import '../services/auth_service.dart';
import '../services/home_widget_sync.dart';
import '../services/notification_service.dart';
import '../services/premium.dart';
import '../services/settings_controller.dart';
import '../ui/app_icons.dart';
import '../ui/calendar_export.dart';
import '../ui/helpers.dart';
import '../ui/palette_picker.dart';
import '../ui/tab_identity.dart';
import 'contacts_screen.dart';
import 'rewards_screen.dart';
import 'stats_screen.dart';
import 'tags_screen.dart';
import 'today_screen.dart';
import 'widget_settings_screen.dart';

bool get isPhoneOs =>
    !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _editName(BuildContext context) async {
    final data = context.read<AppData>();
    final auth = context.read<AuthService>();
    final name = await promptText(
      context,
      title: context.tr('displayName'),
      label: context.tr('name'),
      initial: data.displayName,
      capitalization: TextCapitalization.words,
    );
    if (name == null || name.isEmpty || !context.mounted) return;
    data.setDisplayName(name);
    fire(context, () async {
      await auth.updateDisplayName(name);
      await data.repo.updateDisplayName(data.uid, name, data.projects);
    });
  }

  Future<void> _exportData(BuildContext context) async {
    final data = context.read<AppData>();
    showSnack(context, context.tr('exportPreparing'));
    try {
      final json = await data.repo.exportMyData(data.uid, data.projects);
      final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(json)));
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'application/json', name: 'duha-podaci.json')],
          fileNameOverrides: const ['duha-podaci.json'],
          subject: 'Duha',
        ),
      );
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(context.lang, e));
    }
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final data = context.read<AppData>();
    final auth = context.read<AuthService>();
    final blocking = data.repo.ownedShared(data.uid, data.projects);
    if (blocking.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.tr('deleteAccount')),
          content: Text(ctx.tr('deleteAccountOwns', {'projects': blocking.map((p) => p.name).join(', ')})),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('ok')))],
        ),
      );
      return;
    }
    final ok = await confirm(
      context,
      context.tr('deleteAccountConfirm'),
      okLabel: context.tr('deleteAccount'),
      danger: true,
    );
    if (!ok || !context.mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.lang;
    try {
      await data.repo.deleteMyData(data.uid, data.displayName, data.projects);
      await NotificationService.instance.cancelAll();
      await auth.deleteAccount();
      nav.popUntil((r) => r.isFirst);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(lang, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsController>();
    final data = context.watch<AppData>();
    final tt = Theme.of(context).textTheme;
    const minuteOptions = [0, 15, 30, 60, 120, 1440];

    String minutesLabel(int m) {
      if (m == 0) return context.tr('atDueTime');
      if (m < 60) return context.tr('minutes', {'n': '$m'});
      return context.tr('hours', {'n': '${m ~/ 60}'});
    }

    Widget card(List<Widget> children) => AppCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('settings'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              // Na iPhoneu u Safariju: kako dodati Duhu na početni ekran.
              if (kIsWeb && defaultTargetPlatform == TargetPlatform.iOS)
                AppCard(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.ios_share_rounded),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(context.tr('installIosTitle'), style: tt.titleSmall),
                            const SizedBox(height: 4),
                            Text(context.tr('installIosSteps'), style: tt.bodyMedium),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              SectionHeader(context.tr('profile')),
              card([
                ListTile(
                  leading: MemberAvatar(name: data.displayName, radius: 22),
                  title: Text(data.displayName, style: tt.titleMedium),
                  subtitle: Text(data.email ?? ''),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _editName(context),
                ),
              ]),
              SectionHeader(context.tr('language')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'bs', label: FitText('Bosanski')),
                    ButtonSegment(value: 'en', label: FitText('English')),
                  ],
                  selected: {s.lang},
                  onSelectionChanged: (v) => s.setLang(v.first),
                ),
              ),
              SectionHeader(context.tr('theme')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: const Icon(Icons.brightness_auto_rounded, size: 18),
                      label: FitText(context.tr('themeSystem')),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: const Icon(Icons.light_mode_rounded, size: 18),
                      label: FitText(context.tr('themeLight')),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: const Icon(Icons.dark_mode_rounded, size: 18),
                      label: FitText(context.tr('themeDark')),
                    ),
                  ],
                  selected: {s.themeMode},
                  onSelectionChanged: (v) => s.setTheme(v.first),
                ),
              ),
              SectionHeader(context.tr('accentColor')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: PalettePicker(value: s.palette, onChanged: s.setPalette),
              ),
              if (NotificationService.instance.supported) ...[
                SectionHeader(context.tr('reminders')),
                card([
                  SwitchListTile(
                    title: Text(context.tr('reminders')),
                    subtitle: Text(context.tr('remindersHint')),
                    value: s.remindersEnabled,
                    onChanged: (v) {
                      s.setReminders(v);
                      if (v) NotificationService.instance.requestPermission();
                    },
                  ),
                  ListTile(
                    enabled: s.remindersEnabled,
                    title: Text(context.tr('remindBefore')),
                    trailing: DropdownButton<int>(
                      value: minuteOptions.contains(s.reminderMinutes) ? s.reminderMinutes : 60,
                      underline: const SizedBox(),
                      onChanged: s.remindersEnabled ? (v) => s.setReminderMinutes(v ?? 60) : null,
                      items: [for (final m in minuteOptions) DropdownMenuItem(value: m, child: Text(minutesLabel(m)))],
                    ),
                  ),
                ]),
              ],
              SectionHeader(context.tr('appBehavior')),
              card([
                ListTile(
                  leading: const Icon(Icons.home_outlined),
                  title: Text(context.tr('startTab')),
                  trailing: DropdownButton<int>(
                    value: s.startTab,
                    underline: const SizedBox(),
                    onChanged: (v) => s.setStartTab(v ?? 0),
                    items: [
                      for (final (i, t) in TabIdentity.all.indexed)
                        DropdownMenuItem(value: i, child: Text(context.tr(t.key))),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.inbox_rounded),
                  title: Text(context.tr('defaultProject')),
                  subtitle: Text(switch (data.projectById(s.defaultProjectId ?? '') ?? data.inbox) {
                    final p? => projectName(context, p),
                    null => '',
                  }),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final picked = await showModalBottomSheet<String>(
                      context: context,
                      useSafeArea: true,
                      showDragHandle: true,
                      isScrollControlled: true,
                      builder: (ctx) => ListView(
                        shrinkWrap: true,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 8),
                            child: Text(ctx.tr('defaultProjectHint'), style: Theme.of(ctx).textTheme.bodySmall),
                          ),
                          for (final p in data.projects)
                            ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
                              leading: ProjectBadge(project: p, size: 32),
                              title: Text(projectName(ctx, p)),
                              trailing: (p.isInbox ? s.defaultProjectId == null : s.defaultProjectId == p.id)
                                  ? const Icon(Icons.check_rounded)
                                  : null,
                              onTap: () => Navigator.pop(ctx, p.isInbox ? '' : p.id),
                            ),
                        ],
                      ),
                    );
                    if (picked != null) s.setDefaultProjectId(picked.isEmpty ? null : picked);
                  },
                ),
                if (HomeWidgetSync.supported)
                  ListTile(
                    leading: const Icon(Icons.widgets_outlined),
                    title: Text(context.tr('widgetSettings')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () =>
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WidgetSettingsScreen())),
                  ),
                ListTile(
                  leading: const Icon(Icons.dashboard_customize_outlined),
                  title: Text(context.tr('customizeToday')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showTodayLayout(context),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.palette_outlined),
                  title: Text(context.tr('tabColors')),
                  subtitle: Text(context.tr('tabColorsHint')),
                  value: s.tabColors,
                  onChanged: s.setTabColors,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.celebration_outlined),
                  title: Text(context.tr('celebrations')),
                  subtitle: Text(context.tr('celebrationsHint')),
                  value: s.celebrations,
                  onChanged: s.setCelebrations,
                ),
                ListTile(
                  leading: const Icon(Icons.stars_rounded),
                  title: Text(context.tr('rewards')),
                  subtitle: Text(
                    '${context.tr(Rewards.titleKey(data.score.level))}, ${context.tr('points', {'n': '${data.score.points}'})}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RewardsScreen())),
                ),
              ]),
              SectionHeader(context.tr('more')),
              card([
                ListTile(
                  leading: const Icon(Icons.insights_rounded),
                  title: Text(context.tr('stats')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsScreen())),
                ),
                ListTile(
                  leading: const Icon(AppIcons.tag),
                  title: Text(context.tr('tagsManage')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TagsScreen())),
                ),
                ListTile(
                  leading: const Icon(Icons.people_alt_rounded),
                  title: Text(context.tr('contacts')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ContactsScreen())),
                ),
              ]),
              SectionHeader(context.tr('yourData')),
              card([
                ListTile(
                  leading: const Icon(Icons.event_available_rounded),
                  title: Text(context.tr('exportCalendar')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => exportCalendar(context),
                ),
                ListTile(
                  leading: const Icon(Icons.download_rounded),
                  title: Text(context.tr('exportData')),
                  subtitle: Text(context.tr('exportDataHint')),
                  onTap: () => _exportData(context),
                ),
              ]),
              SectionHeader(context.tr('plan')),
              card([
                ListTile(
                  leading: const Icon(Icons.workspace_premium_outlined),
                  title: Text(context.tr(data.plan == Plan.premium ? 'planPremium' : 'planFree')),
                  subtitle: Text(context.tr('planFreeHint')),
                ),
              ]),
              SectionHeader(context.tr('help')),
              card([
                ListTile(
                  leading: const Icon(Icons.mail_outline_rounded),
                  title: Text(context.tr('feedback')),
                  subtitle: Text(context.tr('feedbackHint')),
                  onTap: Legal.contactEmail.startsWith('POPUNITI')
                      ? null
                      : () => launchUrl(Uri(scheme: 'mailto', path: Legal.contactEmail, query: 'subject=Duha')),
                ),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: Text(context.tr('privacyPolicy')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => LegalScreen.open(context, privacy: true),
                ),
                ListTile(
                  leading: const Icon(Icons.gavel_rounded),
                  title: Text(context.tr('termsOfUse')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => LegalScreen.open(context, privacy: false),
                ),
              ]),
              SectionHeader(context.tr('about')),
              card([
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: Text(context.tr('appName')),
                  subtitle: Text(context.tr('aboutText')),
                ),
                // Prečice imaju smisla samo uz tastaturu (računar, web, tablet s tastaturom).
                if (!isPhoneOs || MediaQuery.sizeOf(context).width >= 640)
                  ListTile(
                    leading: const Icon(Icons.keyboard_rounded),
                    title: Text(context.tr('shortcuts')),
                    subtitle: Text(context.tr('shortcutsText')),
                  ),
              ]),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final auth = context.read<AuthService>();
                    final nav = Navigator.of(context);
                    await NotificationService.instance.cancelAll();
                    nav.popUntil((r) => r.isFirst);
                    await auth.signOut();
                  },
                  icon: const Icon(Icons.logout_rounded),
                  label: Text(context.tr('signOut')),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                  onPressed: () => _deleteAccount(context),
                  icon: const Icon(Icons.person_remove_outlined),
                  label: Text(context.tr('deleteAccount')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Politika privatnosti ili uslovi korištenja.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.privacy});

  final bool privacy;

  static void open(BuildContext context, {required bool privacy}) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => LegalScreen(privacy: privacy)));

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final parts = privacy ? Legal.privacy(context.lang) : Legal.terms(context.lang);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr(privacy ? 'privacyPolicy' : 'termsOfUse'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 40),
            children: [
              for (final (title, body) in parts) ...[
                Text(title, style: tt.titleMedium),
                const SizedBox(height: 6),
                Text(body, style: tt.bodyMedium),
                const SizedBox(height: 18),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
