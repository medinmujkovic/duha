import '../models/task.dart';
import 'task_logic.dart';

/// Stablo zadataka jednog ili više projekata (zadaci i njihovi podzadaci),
/// izgrađeno od liste zadataka koja je trenutno učitana.
class TaskTree {
  TaskTree(Iterable<TaskItem> tasks) {
    for (final t in tasks) {
      _byKey[_key(t.projectId, t.id)] = t;
      final p = t.parentId;
      if (p != null) (_children[_key(t.projectId, p)] ??= []).add(t);
    }
    for (final list in _children.values) {
      list.sort(TaskLogic.compare);
    }
  }

  final Map<String, TaskItem> _byKey = {};
  final Map<String, List<TaskItem>> _children = {};

  static String _key(String projectId, String id) => '$projectId/$id';

  TaskItem? byId(String projectId, String id) => _byKey[_key(projectId, id)];

  List<TaskItem> childrenOf(TaskItem t) => _children[_key(t.projectId, t.id)] ?? const [];

  /// Svi potomci (podzadaci, njihovi podzadaci...), redom od vrha.
  List<TaskItem> descendantsOf(TaskItem t) {
    final out = <TaskItem>[];
    void walk(TaskItem x) {
      for (final c in childrenOf(x)) {
        out.add(c);
        walk(c);
      }
    }

    walk(t);
    return out;
  }

  /// Nadređeni zadaci od vrha do direktnog roditelja (samo učitani).
  List<TaskItem> ancestorsOf(TaskItem t) {
    final out = <TaskItem>[];
    var cur = t;
    final seen = <String>{};
    while (cur.parentId != null && seen.add(cur.parentId!)) {
      final p = byId(cur.projectId, cur.parentId!);
      if (p == null) break;
      out.insert(0, p);
      cur = p;
    }
    return out;
  }

  /// Zadatak je na vrhu liste: nema roditelja ili roditelj nije učitan
  /// (npr. završen je, a podzadatak je ponovo otvoren).
  bool isRoot(TaskItem t) => t.parentId == null || byId(t.projectId, t.parentId!) == null;

  int depthOf(TaskItem t) => ancestorsOf(t).length;
}
