import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/habit.dart';
import '../models/task.dart';

/// Lokalni podsjetnici za rokove zadataka i navike. Rade bez servera:
/// telefon sam zakaže obavještenje. Na webu i desktopu se tiho preskaču.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  // Pravi se tek na podržanim platformama.
  late final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  String _lastSignature = '';

  static const _maxTasks = 40;

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  bool get ready => _ready;

  Future<void> init() async {
    if (!supported || _ready) return;
    try {
      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {
        // Ostaje UTC; zadaci se svejedno zakazuju po apsolutnom vremenu.
      }
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        macOS: DarwinInitializationSettings(),
      );
      await _plugin.initialize(settings: settings);
      _ready = true;
    } catch (e) {
      debugPrint('Notifications init failed: $e');
    }
  }

  Future<void> requestPermission() async {
    if (!_ready) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      debugPrint('Notification permission failed: $e');
    }
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'duha_reminders',
      'Podsjetnici / Reminders',
      channelDescription: 'Rokovi zadataka i navike / Task due dates and habits',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
  );

  /// Trenuci podsjetnika za zadatak. Zadatak bez vlastitih podsjetnika
  /// dobija zadani iz podešavanja ([defaultMinutes] prije roka). Zadatak bez
  /// vremena se računa od 9:00 na dan roka.
  static List<(int, DateTime)> reminderTimes(TaskItem t, int defaultMinutes) {
    final due = t.dueDate;
    if (due == null || t.isDone) return const [];
    final base = t.hasDueTime ? due : DateTime(due.year, due.month, due.day, 9);
    if (t.reminders.isEmpty) {
      return [(-1, t.hasDueTime ? base.subtract(Duration(minutes: defaultMinutes)) : base)];
    }
    return [for (final r in t.reminders) (r, base.subtract(Duration(minutes: r)))];
  }

  /// Ponovo zakazuje podsjetnike za zadatke (najbližih 40) i navike.
  Future<void> sync({
    required List<TaskItem> tasks,
    required List<Habit> habits,
    required bool enabled,
    required int minutesBefore,
    required String Function(TaskItem) taskTitle,
    required String Function(TaskItem) taskBody,
    required String Function(Habit) habitTitle,
    required String habitBody,
  }) async {
    if (!_ready) return;
    final now = DateTime.now();
    final upcoming = <(TaskItem, int, DateTime)>[];
    final habitTimes = <(Habit, int, int)>[];
    if (enabled) {
      for (final t in tasks) {
        for (final (key, at) in reminderTimes(t, minutesBefore)) {
          if (at.isAfter(now)) upcoming.add((t, key, at));
        }
      }
      upcoming.sort((a, b) => a.$3.compareTo(b.$3));
      for (final h in habits) {
        final r = h.reminder;
        if (r == null || h.archived || h.days.isEmpty) continue;
        final parts = r.split(':');
        final hh = int.tryParse(parts.first), mm = int.tryParse(parts.length > 1 ? parts[1] : '0');
        if (hh == null || mm == null) continue;
        habitTimes.add((h, hh, mm));
      }
    }
    final chosen = upcoming.take(_maxTasks).toList();
    final signature = [
      ...chosen.map((e) => '${e.$1.projectId}/${e.$1.id}#${e.$2}@${e.$3.millisecondsSinceEpoch}:${e.$1.title}'),
      ...habitTimes.map((e) => 'h${e.$1.id}@${e.$2}:${e.$3}:${e.$1.days.join()}:${e.$1.name}'),
    ].join('|');
    if (signature == _lastSignature) return;
    _lastSignature = signature;

    try {
      await _plugin.cancelAll();
      for (final (task, key, at) in chosen) {
        await _plugin.zonedSchedule(
          id: _id('t${task.projectId}/${task.id}#$key'),
          title: taskTitle(task),
          body: taskBody(task),
          scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: 'task:${task.projectId}/${task.id}',
        );
      }
      for (final (habit, hh, mm) in habitTimes) {
        for (final wd in habit.daily ? const [0] : habit.days) {
          await _plugin.zonedSchedule(
            id: _id('h${habit.id}#$wd'),
            title: habitTitle(habit),
            body: habitBody,
            scheduledDate: _nextInstance(hh, mm, wd == 0 ? null : wd),
            notificationDetails: _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            matchDateTimeComponents: wd == 0 ? DateTimeComponents.time : DateTimeComponents.dayOfWeekAndTime,
            payload: 'habit:${habit.id}',
          );
        }
      }
    } catch (e) {
      debugPrint('Scheduling reminders failed: $e');
    }
  }

  tz.TZDateTime _nextInstance(int hour, int minute, int? weekday) {
    final now = tz.TZDateTime.now(tz.local);
    var t = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    while (t.isBefore(now) || (weekday != null && t.weekday != weekday)) {
      t = t.add(const Duration(days: 1));
    }
    return t;
  }

  Future<void> cancelAll() async {
    if (!_ready) return;
    _lastSignature = '';
    await _plugin.cancelAll();
  }

  int _id(String key) => key.hashCode & 0x7fffffff;
}
