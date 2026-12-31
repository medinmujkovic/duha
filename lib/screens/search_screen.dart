import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/habit.dart';
import '../models/message.dart';
import '../models/project.dart';
import '../models/sprint.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/helpers.dart';
import '../ui/task_tile.dart';
import 'goals_screen.dart';
import 'habits_screen.dart';
import 'project_screen.dart';

/// Pretraga zadataka, projekata, ciljeva, navika i poruka na jednom mjestu.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  /// Poređenje bez obzira na velika slova i kvačice (č, ć, š, ž, đ).
  static String fold(String s) {
    const map = {'č': 'c', 'ć': 'c', 'š': 's', 'ž': 'z', 'đ': 'd'};
    final lower = s.toLowerCase();
    final b = StringBuffer();
    for (final ch in lower.split('')) {
      b.write(map[ch] ?? ch);
    }
    return b.toString();
  }

  static bool matches(String text, String query) {
    final q = fold(query.trim());
    if (q.isEmpty) return false;
    final t = fold(text);
    return q.split(RegExp(r'\s+')).every(t.contains);
  }

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  String _query = '';

  /// Poruke se učitavaju tek kad se otvori pretraga (zadnjih 300 po projektu).
  final Map<String, List<Message>> _messages = {};

  @override
  void initState() {
    super.initState();
    final data = context.read<AppData>();
    for (final g in data.sharedProjects) {
      data.repo
          .recentMessages(g.id)
          .then((m) {
            if (mounted) setState(() => _messages[g.id] = m);
          })
          .catchError((Object _) {});
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () {
      if (mounted) setState(() => _query = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final q = _query;

    final tasks = <TaskItem>[
      for (final t in data.allOpenTasks)
        if (SearchScreen.matches('${t.title} ${t.description} ${t.tags.join(' ')}', q)) t,
    ];
    final projects = [
      for (final p in data.realProjects)
        if (SearchScreen.matches('${p.name} ${p.sections.map((s) => s.name).join(' ')}', q)) p,
    ];
    final goals = <Goal>[
      for (final g in data.allGoals)
        if (SearchScreen.matches('${g.title} ${g.description}', q)) g,
    ];
    final habits = <Habit>[
      for (final h in data.habits)
        if (SearchScreen.matches(h.name, q)) h,
    ];
    final messages = <(Project, Message)>[
      for (final e in _messages.entries)
        for (final m in e.value)
          if (SearchScreen.matches('${m.text} ${m.authorName}', q) && data.projectById(e.key) != null)
            (data.projectById(e.key)!, m),
    ];
    final none =
        q.trim().isNotEmpty && tasks.isEmpty && projects.isEmpty && goals.isEmpty && habits.isEmpty && messages.isEmpty;

    ListTile tile(IconData icon, Color color, String title, String? sub, VoidCallback onTap) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: color.withValues(alpha: 0.14),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(title),
      subtitle: sub == null ? null : Text(sub),
      onTap: onTap,
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: TextField(
            controller: _q,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: _changed,
            decoration: InputDecoration(
              hintText: context.tr('searchHint'),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _q.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: context.tr('clear'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _q.clear();
                        setState(() => _query = '');
                      },
                    ),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
      ),
      body: q.trim().isEmpty
          ? EmptyState(icon: Icons.search_rounded, text: context.tr('searchIntro'))
          : none
          ? EmptyState(icon: Icons.search_off_rounded, text: context.tr('searchNone', {'q': q.trim()}))
          : ListView(
              padding: const EdgeInsets.only(bottom: 40),
              children: [
                if (tasks.isNotEmpty) SectionHeader(context.tr('tasks'), count: tasks.length),
                for (final t in tasks.take(30))
                  TaskTile(task: t, project: data.projectById(t.projectId), showProject: true, showPath: true),
                if (projects.isNotEmpty) SectionHeader(context.tr('projects'), count: projects.length),
                for (final p in projects)
                  tile(
                    Icons.folder_rounded,
                    Color(p.colorValue),
                    '${p.emoji} ${p.name}'.trim(),
                    p.isShared ? context.tr('membersCount', {'n': '${p.memberIds.length}'}) : null,
                    () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProjectScreen(projectId: p.id))),
                  ),
                if (goals.isNotEmpty) SectionHeader(context.tr('goals'), count: goals.length),
                for (final g in goals)
                  tile(
                    Icons.flag_rounded,
                    Color(g.colorValue),
                    g.title,
                    data.projectById(g.projectId)?.name,
                    () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => GoalDetailScreen(projectId: g.projectId, goalId: g.id),
                      ),
                    ),
                  ),
                if (habits.isNotEmpty) SectionHeader(context.tr('habits'), count: habits.length),
                for (final h in habits)
                  tile(
                    Icons.local_fire_department_rounded,
                    Color(h.colorValue),
                    '${h.emoji} ${h.name}',
                    null,
                    () =>
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: h.id))),
                  ),
                if (messages.isNotEmpty) SectionHeader(context.tr('messages'), count: messages.length),
                for (final (s, m) in messages.take(30))
                  tile(
                    Icons.chat_bubble_rounded,
                    cs.primary,
                    m.text,
                    '${m.authorName}, ${s.name}',
                    () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProjectScreen(projectId: s.id, initialTab: 'chat'),
                      ),
                    ),
                  ),
                if (q.isNotEmpty && messages.isEmpty && _messages.length < data.sharedProjects.length)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      context.tr('searchLoadingMessages'),
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
    );
  }
}
