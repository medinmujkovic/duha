import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../services/app_data.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/settings_controller.dart';
import '../ui/app_icons.dart';
import '../ui/helpers.dart';
import '../ui/palette_picker.dart';
import 'contacts_screen.dart';
import 'stats_screen.dart';
import 'tags_screen.dart';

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
            ],
          ),
        ),
      ),
    );
  }
}
