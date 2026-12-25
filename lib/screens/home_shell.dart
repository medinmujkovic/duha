import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/space.dart';
import '../services/app_data.dart';
import '../services/notification_service.dart';
import '../services/settings_controller.dart';
import '../ui/helpers.dart';
import '../ui/quick_add.dart';
import 'calendar_screen.dart';
import 'goals_screen.dart';
import 'habits_screen.dart';
import 'projects_screen.dart';
import 'settings_screen.dart';
import 'space_screen.dart';
import 'task_detail_screen.dart';
import 'task_editor_screen.dart';
import 'today_screen.dart';

/// Glavni okvir: donji meni na telefonu, bočni na tabletu i računaru.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _Dest {
  const _Dest(this.key, this.icon, this.selected);
  final String key;
  final IconData icon;
  final IconData selected;
}

const _dests = [
  _Dest('today', Icons.wb_sunny_outlined, Icons.wb_sunny_rounded),
  _Dest('calendar', Icons.calendar_month_outlined, Icons.calendar_month_rounded),
  _Dest('habits', Icons.local_fire_department_outlined, Icons.local_fire_department_rounded),
  _Dest('projects', Icons.folder_open_outlined, Icons.folder_rounded),
  _Dest('goals', Icons.flag_outlined, Icons.flag_rounded),
];

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  late final AppData _data;
  late final SettingsController _settings;
  StreamSubscription<(Space, Activity)>? _eventSub;
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    _data = context.read<AppData>();
    _settings = context.read<SettingsController>();
    _data.addListener(_scheduleSync);
    _settings.addListener(_scheduleSync);
    _eventSub = _data.events.listen(_onEvent);
    if (_settings.remindersEnabled) NotificationService.instance.requestPermission();
  }

  @override
  void dispose() {
    _data.removeListener(_scheduleSync);
    _settings.removeListener(_scheduleSync);
    _eventSub?.cancel();
    _syncTimer?.cancel();
    super.dispose();
  }

  void _scheduleSync() {
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(seconds: 2), _syncReminders);
  }

  void _syncReminders() {
    if (!mounted || !NotificationService.instance.ready) return;
    final lang = _settings.lang;
    NotificationService.instance.sync(
      tasks: _data.myTasks,
      habits: _data.habits,
      enabled: _settings.remindersEnabled,
      minutesBefore: _settings.reminderMinutes,
      taskTitle: (t) => AppStrings.of(lang, 'reminderTitle', {'task': t.title}),
      taskBody: (t) {
        final due = t.dueDate!;
        final hh = due.hour.toString().padLeft(2, '0'), mm = due.minute.toString().padLeft(2, '0');
        final when = t.hasDueTime ? '${due.day}.${due.month}. $hh:$mm' : '${due.day}.${due.month}.';
        return AppStrings.of(lang, 'reminderBody', {'when': when});
      },
      habitTitle: (h) => '${h.emoji} ${h.name}',
      habitBody: AppStrings.of(lang, 'habitReminderBody'),
    );
  }

  void _onEvent((Space, Activity) e) {
    if (!mounted) return;
    final (space, a) = e;
    showSnack(
      context,
      '${space.name}: ${activityText(context, a)}',
      action: SnackBarAction(
        label: context.tr('openSpace'),
        onPressed: () {
          final taskId = a.taskId;
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => taskId != null
                ? TaskDetailScreen(spaceId: space.id, taskId: taskId)
                : SpaceScreen(spaceId: space.id, initialTab: 'chat'),
          ));
        },
      ),
    );
  }

  void _newTask() => Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => TaskEditorScreen(spaceId: _data.personal?.id, initialDue: DateTime.now()),
      ));

  void _quickAdd() => showQuickAdd(context);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final rail = width >= 640;
    final extended = width >= 1100;
    const pages = [TodayScreen(), CalendarScreen(), HabitsScreen(), ProjectsScreen(), GoalsScreen()];

    final body = IndexedStack(index: _index, children: pages);
    final fab = _index <= 1
        ? FloatingActionButton.extended(
            heroTag: 'fab',
            onPressed: _quickAdd,
            icon: const Icon(Icons.add_rounded),
            label: Text(context.tr('newTask')),
          )
        : null;

    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyN, control: true): _newTask,
      const SingleActivator(LogicalKeyboardKey.keyN, meta: true): _newTask,
      const SingleActivator(LogicalKeyboardKey.keyK, control: true): _quickAdd,
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _quickAdd,
      for (var i = 0; i < _dests.length; i++)
        SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i), alt: true): () =>
            setState(() => _index = i),
    };

    return CallbackShortcuts(
      bindings: shortcuts,
      child: Focus(
        autofocus: true,
        child: rail
            ? Scaffold(
                floatingActionButton: fab,
                body: Row(children: [
                  NavigationRail(
                    extended: extended,
                    selectedIndex: _index,
                    onDestinationSelected: (i) => setState(() => _index = i),
                    labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                    leading: Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 16),
                      child: _Logo(extended: extended),
                    ),
                    trailing: Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(padding: const EdgeInsets.only(bottom: 16), child: ProfileButton()),
                      ),
                    ),
                    destinations: [
                      for (final d in _dests)
                        NavigationRailDestination(
                          icon: Icon(d.icon),
                          selectedIcon: Icon(d.selected),
                          label: Text(context.tr(d.key)),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1000), child: body),
                    ),
                  ),
                ]),
              )
            : Scaffold(
                body: body,
                floatingActionButton: fab,
                bottomNavigationBar: NavigationBar(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  destinations: [
                    for (final d in _dests)
                      NavigationDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selected),
                        label: context.tr(d.key),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({required this.extended});

  final bool extended;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mark = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [cs.primary, cs.tertiary]),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.done_all_rounded, color: Colors.white),
    );
    if (!extended) return mark;
    return Row(children: [
      mark,
      const SizedBox(width: 12),
      Text('Duha', style: Theme.of(context).textTheme.titleLarge),
    ]);
  }
}

/// Avatar korisnika; otvara postavke.
class ProfileButton extends StatelessWidget {
  const ProfileButton({super.key});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    return IconButton(
      tooltip: context.tr('settings'),
      onPressed: () =>
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
      icon: MemberAvatar(name: data.displayName, radius: 16),
    );
  }
}
