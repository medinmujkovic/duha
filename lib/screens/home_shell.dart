import 'dart:async';

import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../ui/confetti.dart';
import '../logic/rewards.dart';
import '../models/activity.dart';
import '../models/project.dart';
import '../services/app_data.dart';
import '../services/home_widget_sync.dart';
import '../services/notification_service.dart';
import '../services/settings_controller.dart';
import '../ui/helpers.dart';
import '../ui/tab_identity.dart';
import '../ui/palette.dart';
import '../ui/quick_add.dart';
import 'calendar_screen.dart';
import 'goals_screen.dart';
import 'habits_screen.dart';
import 'projects_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'project_screen.dart';
import 'task_detail_screen.dart';
import 'widget_settings_screen.dart';
import 'task_editor_screen.dart';
import 'today_screen.dart';

/// Glavni okvir: donji meni na telefonu, bočni na tabletu i računaru.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

final _dests = TabIdentity.all;

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  late final AppData _data;
  late final SettingsController _settings;
  StreamSubscription<(Project, Activity)>? _eventSub;
  StreamSubscription<Uri?>? _widgetSub;
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    _data = context.read<AppData>();
    _settings = context.read<SettingsController>();
    _index = _settings.startTab;
    _data.addListener(_scheduleSync);
    _settings.addListener(_scheduleSync);
    _eventSub = _data.events.listen(_onEvent);
    _listenWidget();
    if (_settings.remindersEnabled) NotificationService.instance.requestPermission();
  }

  @override
  void dispose() {
    _data.removeListener(_scheduleSync);
    _settings.removeListener(_scheduleSync);
    _eventSub?.cancel();
    _widgetSub?.cancel();
    _syncTimer?.cancel();
    super.dispose();
  }

  Score? _lastScore;

  /// Novi nivo ili ispunjen dnevni cilj: kratko slavlje.
  void _checkRewards() {
    if (!_data.loaded || !mounted) return;
    final s = _data.score;
    final prev = _lastScore;
    _lastScore = s;
    if (prev == null) return;
    final now = DateTime.now();
    final goal = _settings.dailyGoal;
    String? text;
    if (s.level > prev.level) {
      text = context.tr('levelUp', {'level': '${s.level}', 'title': context.tr(Rewards.titleKey(s.level))});
    } else if (prev.today(now) < goal && s.today(now) >= goal) {
      text = context.tr('goalReached', {'n': '${Rewards.goalStreak(s.days, goal, now)}'});
    }
    if (text == null) return;
    celebrate(context);
    showSnack(context, text);
  }

  void _scheduleSync() {
    _checkRewards();
    _pushWidget();
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(seconds: 2), _syncReminders);
  }

  /// Dodir na widget početnog ekrana: "duha://add", "duha://task?key=..." ili "duha://today".
  void _listenWidget() {
    if (!HomeWidgetSync.supported) return;
    HomeWidget.initiallyLaunchedFromHomeWidget().then(_onWidgetUri).catchError((Object _) {});
    _widgetSub = HomeWidget.widgetClicked.listen(_onWidgetUri, onError: (Object _) {});
  }

  void _onWidgetUri(Uri? uri) {
    if (uri == null || !mounted) return;
    setState(() => _index = 0);
    switch (uri.host) {
      case 'widget':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WidgetSettingsScreen()));
      case 'add':
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) showQuickAdd(context);
        });
      case 'task':
        final key = uri.queryParameters['key'] ?? '';
        final slash = key.indexOf('/');
        if (slash > 0) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => TaskDetailScreen(projectId: key.substring(0, slash), taskId: key.substring(slash + 1)),
            ),
          );
        }
    }
  }

  bool _widgetQueued = false;

  /// Widget se osvježava odmah (jednom po okviru), podsjetnici malo kasnije.
  void _pushWidget() {
    if (_widgetQueued) return;
    _widgetQueued = true;
    scheduleMicrotask(() {
      _widgetQueued = false;
      if (!mounted) return;
      HomeWidgetSync.push(
        _data,
        _settings.lang,
        source: _settings.widgetSource,
        style: _settings.widgetStyle,
        rows: _settings.widgetRows,
      );
    });
  }

  void _syncReminders() {
    if (!mounted) return;
    if (!NotificationService.instance.ready) return;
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

  void _onEvent((Project, Activity) e) {
    if (!mounted) return;
    final (project, a) = e;
    showSnack(
      context,
      '${project.name}: ${activityText(context, a)}',
      action: SnackBarAction(
        label: context.tr('open'),
        onPressed: () {
          final taskId = a.taskId;
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => taskId != null
                  ? TaskDetailScreen(projectId: project.id, taskId: taskId)
                  : ProjectScreen(projectId: project.id, initialTab: 'chat'),
            ),
          );
        },
      ),
    );
  }

  void _newTask() => Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => TaskEditorScreen(projectId: _data.inbox?.id, initialDue: DateTime.now()),
    ),
  );

  void _quickAdd() => showQuickAdd(context);

  /// Dugme "+" radi ono što odgovara otvorenom ekranu.
  (String, VoidCallback) _addAction(BuildContext context) => switch (_index) {
    2 => (context.tr('newHabit'), () => showHabitEditor(context)),
    3 => (context.tr('add'), () => ProjectsScreen.showAddSheet(context)),
    4 => (context.tr('newGoal'), () => openGoalEditor(context)),
    _ => (context.tr('newTask'), _quickAdd),
  };

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final rail = width >= 640;
    final extended = width >= 1100;
    const pages = [TodayScreen(), CalendarScreen(), HabitsScreen(), ProjectsScreen(), GoalsScreen()];
    final body = _PageSwitcher(
      index: _index,
      children: [for (var i = 0; i < pages.length; i++) TabTheme(tab: _dests[i], child: pages[i])],
    );
    final (addLabel, onAdd) = _addAction(context);

    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyN, control: true): _quickAdd,
      const SingleActivator(LogicalKeyboardKey.keyN, meta: true): _quickAdd,
      const SingleActivator(LogicalKeyboardKey.keyN, control: true, shift: true): _newTask,
      const SingleActivator(LogicalKeyboardKey.keyN, meta: true, shift: true): _newTask,
      const SingleActivator(LogicalKeyboardKey.keyK, control: true): () => SearchButton.open(context),
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () => SearchButton.open(context),
      for (var i = 0; i < _dests.length; i++)
        SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i), alt: true): () =>
            setState(() => _index = i),
    };

    void select(int i) {
      if (i == _index) return;
      HapticFeedback.selectionClick();
      setState(() => _index = i);
    }

    return CallbackShortcuts(
      bindings: shortcuts,
      child: Focus(
        autofocus: true,
        child: rail
            ? Scaffold(
                body: Row(
                  children: [
                    NavigationRail(
                      extended: extended,
                      selectedIndex: _index,
                      onDestinationSelected: select,
                      labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                      leading: Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 12),
                        child: Column(
                          children: [
                            _Logo(extended: extended),
                            const SizedBox(height: 20),
                            extended
                                ? FloatingActionButton.extended(
                                    heroTag: 'fab',
                                    onPressed: onAdd,
                                    shape: const StadiumBorder(),
                                    icon: const Icon(Icons.add_rounded),
                                    label: Text(addLabel),
                                  )
                                : FloatingActionButton(
                                    heroTag: 'fab',
                                    tooltip: addLabel,
                                    onPressed: onAdd,
                                    child: const Icon(Icons.add_rounded),
                                  ),
                          ],
                        ),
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
                            selectedIcon: Icon(d.selected, color: d.colorIn(context)),
                            label: Text(context.tr(d.key)),
                          ),
                      ],
                    ),
                    VerticalDivider(width: 1, color: Theme.of(context).colorScheme.outlineVariant),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1000), child: body),
                      ),
                    ),
                  ],
                ),
              )
            : Scaffold(
                extendBody: true,
                body: body,
                bottomNavigationBar: _Dock(index: _index, onSelect: select, addLabel: addLabel, onAdd: onAdd),
              ),
      ),
    );
  }
}

/// Prelaz između ekrana menija: stari ekran nestaje, novi se pojavi uz blago
/// približavanje. Svi ekrani ostaju živi, pa se ne gubi pozicija liste.
class _PageSwitcher extends StatefulWidget {
  const _PageSwitcher({required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<_PageSwitcher> createState() => _PageSwitcherState();
}

class _PageSwitcherState extends State<_PageSwitcher> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );
  int? _previous;

  @override
  void didUpdateWidget(_PageSwitcher old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _previous = old.index;
      _c.forward(from: 0).whenComplete(() {
        if (mounted) setState(() => _previous = null);
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    final incoming = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.3, 1, curve: Curves.easeOutCubic),
    );
    final outgoing = CurvedAnimation(
      parent: _c,
      curve: const Interval(0, 0.3, curve: Curves.easeIn),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          if (i == widget.index)
            FadeTransition(
              key: ValueKey('p$i'),
              opacity: reduce ? kAlwaysCompleteAnimation : incoming,
              child: ScaleTransition(
                scale: reduce ? kAlwaysCompleteAnimation : Tween(begin: 0.97, end: 1.0).animate(incoming),
                child: widget.children[i],
              ),
            )
          else if (i == _previous && !reduce)
            IgnorePointer(
              key: ValueKey('p$i'),
              child: ExcludeSemantics(
                child: FadeTransition(opacity: ReverseAnimation(outgoing), child: widget.children[i]),
              ),
            )
          else
            Offstage(
              key: ValueKey('p$i'),
              child: TickerMode(enabled: false, child: widget.children[i]),
            ),
      ],
    );
  }
}

/// Plutajući donji meni: izabrana stavka se raširi i pokaže naziv, a dugme
/// "+" stoji odvojeno desno i nikad ne prekriva listu.
class _Dock extends StatelessWidget {
  const _Dock({required this.index, required this.onSelect, required this.addLabel, required this.onAdd});

  final int index;
  final ValueChanged<int> onSelect;
  final String addLabel;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hero = context.duha.hero;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.0,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 68,
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(34),
                    border: Border.all(color: cs.outlineVariant.withValues(alpha: dark ? 0.9 : 0.6)),
                    boxShadow: [
                      BoxShadow(
                        color: hero.first.withValues(alpha: dark ? 0.35 : 0.14),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final w = c.maxWidth / _dests.length;
                      return Stack(
                        children: [
                          // Indikator klizi do izabrane stavke.
                          AnimatedPositioned(
                            duration: const Duration(milliseconds: 320),
                            curve: Curves.easeOutBack,
                            left: w * index + (w - 52) / 2,
                            top: 2,
                            width: 52,
                            height: 30,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 320),
                              decoration: BoxDecoration(
                                color: _dests[index].colorIn(context).withValues(alpha: dark ? 0.28 : 0.16),
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              for (var i = 0; i < _dests.length; i++)
                                SizedBox(
                                  width: w,
                                  child: _DockItem(dest: _dests[i], selected: i == index, onTap: () => onSelect(i)),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Tooltip(
                message: addLabel,
                child: Semantics(
                  button: true,
                  label: addLabel,
                  child: Material(
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: Ink(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: hero, begin: Alignment.topLeft, end: Alignment.bottomRight),
                        boxShadow: [
                          BoxShadow(
                            color: hero.last.withValues(alpha: 0.45),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          onAdd();
                        },
                        child: const Icon(Icons.add_rounded, size: 32, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({required this.dest, required this.selected, required this.onTap});

  final TabIdentity dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final label = context.tr(dest.key);
    final color = selected ? dest.colorIn(context) : cs.onSurfaceVariant;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: 30,
              child: AnimatedScale(
                scale: selected ? 1.08 : 1,
                duration: const Duration(milliseconds: 220),
                child: Icon(selected ? dest.selected : dest.icon, size: 23, color: color),
              ),
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FitText(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
          ],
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
    final mark = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.asset('assets/icon/icon.png', width: 40, height: 40),
    );
    if (!extended) return mark;
    return Row(
      children: [
        mark,
        const SizedBox(width: 12),
        Text('Duha', style: Theme.of(context).textTheme.titleLarge),
      ],
    );
  }
}

/// Lupa za pretragu svega (na računaru i Ctrl+K).
class SearchButton extends StatelessWidget {
  const SearchButton({super.key, this.color});

  final Color? color;

  static void open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen()));

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.tr('search'),
    onPressed: () => open(context),
    icon: Icon(Icons.search_rounded, color: color),
  );
}

/// Avatar korisnika; otvara postavke.
class ProfileButton extends StatelessWidget {
  const ProfileButton({super.key});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    return IconButton(
      tooltip: context.tr('settings'),
      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
      icon: MemberAvatar(name: data.displayName, radius: 16),
    );
  }
}
