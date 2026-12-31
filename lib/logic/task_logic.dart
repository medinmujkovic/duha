import '../models/task.dart';
import 'description_logic.dart';

/// Čista logika zadataka, bez Firebasea, da bi se mogla testirati.
class TaskLogic {
  TaskLogic._();

  /// Da li korisnik [uid] smije označiti (ili poništiti) ovaj zadatak, odnosno
  /// svoj dio zajedničkog zadatka.
  static bool canToggle(TaskItem t, String uid) {
    switch (t.type) {
      case TaskType.shared:
        return t.assigneeIds.contains(uid);
      case TaskType.single:
        return t.assigneeIds.isEmpty || t.assigneeIds.contains(uid) || t.createdBy == uid;
      case TaskType.anyone:
        return true;
    }
  }

  /// Broj završenih dijelova zajedničkog zadatka.
  static int doneParts(TaskItem t) => t.assigneeIds.where((id) => t.parts[id]?.done == true).length;

  /// Napredak od 0.0 do 1.0.
  static double progress(TaskItem t) {
    if (t.type == TaskType.shared && t.assigneeIds.isNotEmpty) {
      return doneParts(t) / t.assigneeIds.length;
    }
    return t.isDone ? 1.0 : 0.0;
  }

  static bool allPartsDone(TaskItem t) =>
      t.assigneeIds.isNotEmpty && t.assigneeIds.every((id) => t.parts[id]?.done == true);

  /// Zajednički zadatak kojem su svi dijelovi završeni, a sam zadatak još nije
  /// zatvoren (npr. dva člana su istovremeno završila svoj dio bez interneta).
  static bool needsReconcile(TaskItem t) => t.type == TaskType.shared && !t.isDone && allPartsDone(t);

  /// Primjenjuje označavanje ili poništavanje i vraća novo stanje zadatka.
  /// Kod zajedničkog zadatka mijenja se samo dio korisnika [uid]; zadatak se
  /// sam zatvara kad su svi dijelovi završeni, a ponovo otvara ako neko
  /// poništi svoj dio.
  static TaskItem applyToggle(TaskItem t, String uid, bool done, DateTime now) {
    if (!canToggle(t, uid)) {
      throw StateError('not-allowed');
    }
    if (t.type == TaskType.shared) {
      final parts = Map<String, TaskPart>.from(t.parts);
      parts[uid] = TaskPart(done: done, doneAt: done ? now : null);
      final next = t.copyWith(parts: parts);
      if (allPartsDone(next)) {
        return next.copyWith(status: TaskStatus.done, completedAt: now, completedBy: uid);
      }
      final anyDone = next.assigneeIds.any((id) => parts[id]?.done == true);
      return next.copyWith(
        status: anyDone ? TaskStatus.inProgress : (t.isDone ? TaskStatus.inProgress : t.status),
        clearCompleted: true,
      );
    }
    if (done) {
      return t.copyWith(status: TaskStatus.done, completedAt: now, completedBy: uid);
    }
    return t.copyWith(status: TaskStatus.todo, clearCompleted: true);
  }

  /// Sljedeći rok za ponavljajući zadatak.
  static DateTime nextDueDate(DateTime due, Recurrence r, {int every = 1, List<int> days = const []}) {
    DateTime plus(int n) => DateTime(due.year, due.month, due.day + n, due.hour, due.minute);
    switch (r) {
      case Recurrence.none:
        return due;
      case Recurrence.daily:
        return plus(1);
      case Recurrence.interval:
        return plus(every < 1 ? 1 : every);
      case Recurrence.weekdays:
        var n = 1;
        while (plus(n).weekday > DateTime.friday) {
          n++;
        }
        return plus(n);
      case Recurrence.days:
        if (days.isEmpty) return plus(7);
        for (var n = 1; n <= 7; n++) {
          if (days.contains(plus(n).weekday)) return plus(n);
        }
        return plus(7);
      case Recurrence.weekly:
        return DateTime(due.year, due.month, due.day + 7, due.hour, due.minute);
      case Recurrence.monthly:
        final y = due.month == 12 ? due.year + 1 : due.year;
        final m = due.month == 12 ? 1 : due.month + 1;
        final lastDay = DateTime(y, m + 1, 0).day;
        final d = due.day > lastDay ? lastDay : due.day;
        return DateTime(y, m, d, due.hour, due.minute);
    }
  }

  static final RegExp _recurSuffix = RegExp(r'_r\d{8}$');

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}'
      '${d.month.toString().padLeft(2, '0')}'
      '${d.day.toString().padLeft(2, '0')}';

  /// Novi primjerak ponavljajućeg zadatka nakon što je tekući završen.
  /// ID je predvidiv (izvorni ID + datum), pa dvostruki upis ne pravi duplikat.
  static TaskItem? nextOccurrence(TaskItem t, DateTime now) {
    if (t.recurrence == Recurrence.none) return null;
    final base = t.dueDate ?? DateTime(now.year, now.month, now.day, 9);
    DateTime step(DateTime d) => nextDueDate(d, t.recurrence, every: t.repeatEvery, days: t.repeatDays);
    var nextDue = step(base);
    // Ako je zadatak dugo kasnio, preskoči termine koji su već prošli.
    var guard = 0;
    while (nextDue.isBefore(DateTime(now.year, now.month, now.day)) && guard < 400) {
      nextDue = step(nextDue);
      guard++;
    }
    final rootId = t.id.replaceAll(_recurSuffix, '');
    return t.copyWith(
      id: '${rootId}_r${_ymd(nextDue)}',
      status: TaskStatus.todo,
      parts: {for (final id in t.assigneeIds) id: const TaskPart()},
      description: DescriptionLogic.uncheckAll(t.description),
      subCount: 0,
      subDone: 0,
      dueDate: nextDue,
      clearCompleted: true,
      commentCount: 0,
    );
  }

  /// Zadatak čeka neki od zadataka iz [blockedBy] koji je još otvoren.
  static bool isBlocked(TaskItem t, Set<String> openIds) => t.blockedBy.any(openIds.contains);

  // ---------- Datumi ----------

  static DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Najduže trajanje koje se razvija po danima (zaštita od pogrešnog unosa).
  static const _maxSpanDays = 366;

  /// Dani na koje zadatak pada: dan roka, ili svi dani od početka do kraja.
  static List<DateTime> daysOf(TaskItem t) {
    final due = t.dueDate;
    if (due == null) return const [];
    final start = dayOf(due);
    final end = t.endDate == null ? start : dayOf(t.endDate!);
    final n = end.difference(start).inDays.clamp(0, _maxSpanDays);
    return [for (var i = 0; i <= n; i++) DateTime(start.year, start.month, start.day + i)];
  }

  static bool isOverdue(TaskItem t, DateTime now) {
    // Kod termina s krajem kasni se tek kad prođe kraj.
    final due = t.endDate ?? t.dueDate;
    if (due == null || t.isDone) return false;
    if (t.hasDueTime) return due.isBefore(now);
    return dayOf(due).isBefore(dayOf(now));
  }

  static bool isDueToday(TaskItem t, DateTime now) {
    final due = t.dueDate;
    return due != null && dayOf(due) == dayOf(now);
  }

  /// Da li se zadatak tiče korisnika (za prikaze Danas i Nadolazeće).
  /// U Inboxu i projektu bez drugih članova svi zadaci su korisnikovi. U
  /// podijeljenom projektu: dodijeljeni zadaci, a kod zajedničkih samo dok
  /// korisnik nije završio svoj dio.
  static bool isMine(TaskItem t, String uid, {required bool personal}) {
    if (t.isDone) return false;
    if (personal) return true;
    switch (t.type) {
      case TaskType.shared:
        return t.assigneeIds.contains(uid) && t.parts[uid]?.done != true;
      case TaskType.anyone:
        return t.assigneeIds.isEmpty || t.assigneeIds.contains(uid);
      case TaskType.single:
        return t.assigneeIds.contains(uid) || (t.assigneeIds.isEmpty && t.createdBy == uid);
    }
  }

  /// Sortiranje: prvo zakašnjeli, pa po roku, pa po prioritetu.
  static int compare(TaskItem a, TaskItem b) {
    final ad = a.dueDate, bd = b.dueDate;
    if (ad != null && bd != null) {
      final c = ad.compareTo(bd);
      if (c != 0) return c;
    } else if (ad != null) {
      return -1;
    } else if (bd != null) {
      return 1;
    }
    final p = b.priority.compareTo(a.priority);
    if (p != 0) return p;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }
}
