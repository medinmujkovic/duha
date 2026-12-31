import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import '../firebase_options.dart';
import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../models/task.dart';
import 'app_data.dart';

/// Widget "Danas" na početnom ekranu Androida.
///
/// Aplikacija upisuje do [maxRows] zadataka u dijeljene postavke, a widget ih
/// prikazuje (android/.../TodayWidgetProvider.kt). Kvačica u widgetu pokreće
/// [widgetBackgroundCallback] bez otvaranja aplikacije.
class HomeWidgetSync {
  HomeWidgetSync._();

  static const maxRows = 5;
  static const _provider = 'TodayWidgetProvider';

  /// Isključeno u testovima, gdje Android dio widgeta ne postoji.
  @visibleForTesting
  static bool enabled = true;

  /// Widget postoji samo u Android aplikaciji.
  static bool get supported => enabled && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static String _lastSignature = '';

  /// Šta widget prikazuje: 'today' (plan, kasni, danas), 'plan', 'tomorrow'
  /// ili ID projekta.
  static List<TaskItem> pick(AppData data, {String source = 'today', int rows = maxRows}) {
    final now = data.now;
    final seen = <String>{};
    final out = <TaskItem>[];
    void add(Iterable<TaskItem> list) {
      for (final t in list) {
        if (out.length >= rows) return;
        if (seen.add(AppData.taskKey(t))) out.add(t);
      }
    }

    final mine = data.myTasks;
    final tomorrow = TaskLogic.dayOf(now).add(const Duration(days: 1));
    switch (source) {
      case 'plan':
        add(data.myDayTasks);
      case 'tomorrow':
        add(mine.where((t) => t.dueDate != null && TaskLogic.dayOf(t.dueDate!) == tomorrow));
      case 'today':
        add(data.myDayTasks);
        add(mine.where((t) => TaskLogic.isOverdue(t, now)));
        add(mine.where((t) => TaskLogic.isDueToday(t, now)));
      default:
        add(data.openIn(source).where((t) => t.parentId == null));
    }
    return out;
  }

  /// Naslov widgeta prema izvoru.
  static String title(AppData data, String source, String lang) => switch (source) {
    'today' => AppStrings.of(lang, 'today'),
    'plan' => AppStrings.of(lang, 'myDay'),
    'tomorrow' => AppStrings.of(lang, 'tomorrow'),
    _ => () {
      final p = data.projectById(source);
      if (p == null) return AppStrings.of(lang, 'today');
      return p.isInbox ? AppStrings.of(lang, 'inbox') : '${p.emoji} ${p.name}'.trim();
    }(),
  };

  /// Opis ispod naslova zadatka u widgetu (vrijeme, "Kasni", projekat).
  static String meta(AppData data, TaskItem t, String lang) {
    final parts = <String>[];
    final due = t.dueDate;
    if (due != null) {
      if (TaskLogic.isOverdue(t, data.now)) {
        parts.add(AppStrings.of(lang, 'overdue'));
      } else if (t.hasDueTime) {
        parts.add('${due.hour.toString().padLeft(2, '0')}:${due.minute.toString().padLeft(2, '0')}');
      }
    }
    final p = data.projectById(t.projectId);
    if (p != null && !p.isInbox) parts.add('${p.emoji} ${p.name}'.trim());
    return parts.join(', ');
  }

  /// Upisuje podatke za widget i traži da se ponovo iscrta (samo kad se nešto promijenilo).
  static Future<void> push(
    AppData data,
    String lang, {
    String source = 'today',
    String style = 'teal',
    int rows = maxRows,
  }) async {
    if (!supported || !data.loaded) return;
    // Izvor koji više ne postoji (obrisan projekat) vraća se na Danas.
    final src = const ['today', 'plan', 'tomorrow'].contains(source) || data.projectById(source) != null
        ? source
        : 'today';
    final tasks = pick(data, source: src, rows: rows.clamp(1, maxRows));
    final open = src == 'today'
        ? data.myTasks.where((t) => TaskLogic.isDueToday(t, data.now) || TaskLogic.isOverdue(t, data.now)).length
        : tasks.length;
    final keys = {for (final t in tasks) AppData.taskKey(t)};
    // Kvačica u widgetu sakrije red odmah; skrivenim ostaju samo zadaci koji
    // su još na listi (upis u bazu još traje).
    String pending = '';
    try {
      pending = (await HomeWidget.getWidgetData<String>('w_pending') ?? '')
          .split(',')
          .where((k) => k.isNotEmpty && keys.contains(k))
          .join(',');
    } catch (_) {}
    final values = <String, String>{
      'w_title': title(data, src, lang),
      'w_count': open == 0 ? '' : '$open',
      'w_empty': AppStrings.of(lang, 'widgetEmpty'),
      'w_style': style,
      'w_pending': pending,
      'w_n': '${tasks.length}',
      for (final (i, t) in tasks.indexed) ...{
        'w_${i}_title': t.title,
        'w_${i}_meta': meta(data, t, lang),
        'w_${i}_key': '${t.projectId}/${t.id}',
        'w_${i}_late': TaskLogic.isOverdue(t, data.now) ? '1' : '0',
      },
    };
    final signature = values.entries.map((e) => '${e.key}=${e.value}').join('|');
    if (signature == _lastSignature) return;
    _lastSignature = signature;
    try {
      for (final e in values.entries) {
        await HomeWidget.saveWidgetData<String>(e.key, e.value);
      }
      await HomeWidget.updateWidget(androidName: _provider);
    } catch (e) {
      debugPrint('Home widget update failed: $e');
    }
  }

  /// Ponudi dodavanje widgeta na početni ekran (ako launcher to podržava).
  static Future<bool> requestPin() async {
    if (!supported) return false;
    try {
      if (await HomeWidget.isRequestPinWidgetSupported() != true) return false;
      await HomeWidget.requestPinWidget(androidName: _provider);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Skida oznaku "čeka upis" s reda (nakon upisa ili ako upis nije uspio).
  static Future<void> clearPending(String key) async {
    final list = (await HomeWidget.getWidgetData<String>('w_pending') ?? '').split(',')
      ..removeWhere((k) => k.isEmpty || k == key);
    await HomeWidget.saveWidgetData<String>('w_pending', list.join(','));
  }

  /// Uklanja red iz widgeta odmah nakon štikliranja, prije nego se aplikacija javi.
  static Future<void> removeRow(String key) async {
    final n = int.tryParse(await HomeWidget.getWidgetData<String>('w_n') ?? '') ?? 0;
    final rows = <Map<String, String>>[];
    for (var i = 0; i < n; i++) {
      final k = await HomeWidget.getWidgetData<String>('w_${i}_key');
      if (k == key) continue;
      rows.add({
        'title': await HomeWidget.getWidgetData<String>('w_${i}_title') ?? '',
        'meta': await HomeWidget.getWidgetData<String>('w_${i}_meta') ?? '',
        'key': k ?? '',
        'late': await HomeWidget.getWidgetData<String>('w_${i}_late') ?? '0',
      });
    }
    for (final (i, r) in rows.indexed) {
      for (final e in r.entries) {
        await HomeWidget.saveWidgetData<String>('w_${i}_${e.key}', e.value);
      }
    }
    await HomeWidget.saveWidgetData<String>('w_n', '${rows.length}');
    _lastSignature = '';
    await HomeWidget.updateWidget(androidName: _provider);
  }

  /// Poveže kvačicu iz widgeta s pozadinskom radnjom (poziva se pri pokretanju).
  static Future<void> registerCallback() async {
    if (!supported) return;
    try {
      await HomeWidget.registerInteractivityCallback(widgetBackgroundCallback);
    } catch (e) {
      debugPrint('Home widget callback registration failed: $e');
    }
  }
}

/// Kvačica u widgetu: `duha://toggle?key=projekat/zadatak`. Radi u posebnom
/// pozadinskom procesu, bez otvaranja aplikacije.
@pragma('vm:entry-point')
Future<void> widgetBackgroundCallback(Uri? uri) async {
  if (uri == null || uri.host != 'toggle') return;
  final key = uri.queryParameters['key'] ?? '';
  final slash = key.indexOf('/');
  if (slash <= 0) return;
  WidgetsFlutterBinding.ensureInitialized();
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    final user = FirebaseAuth.instance.currentUser ?? await FirebaseAuth.instance.authStateChanges().first;
    if (user == null) return;
    final repo = Repository(FirebaseFirestore.instance);
    final task = await repo.getTask(key.substring(0, slash), key.substring(slash + 1));
    if (task == null || task.isDone || !TaskLogic.canToggle(task, user.uid)) return;
    // Zadatak koji čeka drugi zadatak ne može se završiti ni iz widgeta.
    for (final id in task.blockedBy) {
      final b = await repo.getTask(task.projectId, id);
      if (b != null && !b.isDone) return;
    }
    final name = user.displayName ?? user.email?.split('@').first ?? '';
    await repo.toggleNow(task, user.uid, name, true, openDescendants: await repo.fetchOpenDescendants(task));
    await HomeWidgetSync.removeRow(key);
  } catch (e) {
    debugPrint('Widget toggle failed: $e');
  } finally {
    // Red je već sakriven u widgetu; ako upis nije uspio, ponovo se pojavi.
    try {
      await HomeWidgetSync.clearPending(key);
      await HomeWidget.updateWidget(androidName: 'TodayWidgetProvider');
    } catch (_) {}
  }
}
