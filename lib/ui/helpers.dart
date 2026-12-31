import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import 'habit_widgets.dart';
import 'palette.dart';
import '../logic/task_logic.dart';
import '../models/activity.dart';
import '../models/project.dart';
import '../models/task.dart';

/// Pokreće radnju nad bazom bez blokiranja interfejsa i prikazuje grešku
/// ako je server odbije.
void fire(BuildContext context, Future<void> Function() action) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final lang = context.lang;
  void show(Object e) => messenger?.showSnackBar(SnackBar(content: Text(friendlyError(lang, e))));
  try {
    action().catchError(show);
  } catch (e) {
    show(e);
  }
}

String friendlyError(String lang, Object e) {
  if (e is StateError && e.message == 'not-allowed') return AppStrings.of(lang, 'notAllowed');
  if (e is FirebaseAuthException) {
    // Najčešće greške pri prijavi i registraciji, jasno i na jeziku aplikacije.
    final key = switch (e.code) {
      'email-already-in-use' => 'authEmailInUse',
      'invalid-email' => 'authInvalidEmail',
      'weak-password' => 'authWeakPassword',
      'wrong-password' ||
      'invalid-credential' ||
      'user-not-found' ||
      'INVALID_LOGIN_CREDENTIALS' => 'authWrongPassword',
      'too-many-requests' => 'authTooMany',
      'network-request-failed' => 'authNetwork',
      'user-disabled' => 'authDisabled',
      'operation-not-allowed' => 'authNotEnabled',
      'requires-recent-login' => 'authRecentLogin',
      'app-not-authorized' || 'invalid-cert-hash' || 'missing-client-identifier' => 'authGoogleSetup',
      'popup-closed-by-user' || 'web-context-canceled' || 'canceled' || 'cancelled-popup-request' => 'authCanceled',
      _ => null,
    };
    if (key != null) return AppStrings.of(lang, key);
    return AppStrings.of(lang, 'errAuth', {'msg': e.message ?? e.code});
  }
  if (e is FirebaseException && e.code == 'permission-denied') {
    return AppStrings.of(lang, 'notAllowed');
  }
  final msg = e is FirebaseException ? (e.message ?? e.code) : e.toString();
  return AppStrings.of(lang, 'error', {'msg': msg});
}

/// Koliko dugo se kratka poruka vidi.
const snackDuration = Duration(seconds: 4);

/// Kratka poruka na dnu ekrana. Nestaje sama i kad ima dugme (npr. "Poništi");
/// Flutter je inače ostavlja dok se dugme ne pritisne.
void showSnack(BuildContext context, String text, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), action: action, persist: false, duration: snackDuration));
}

String formatDue(BuildContext context, DateTime due, bool hasTime) {
  final lang = context.lang;
  final now = DateTime.now();
  final d = TaskLogic.dayOf(due);
  final diff = d.difference(TaskLogic.dayOf(now)).inDays;
  String day;
  if (diff == 0) {
    day = context.tr('today');
  } else if (diff == 1) {
    day = context.tr('tomorrow');
  } else if (diff == -1) {
    day = context.tr('yesterday');
  } else if (diff > 1 && diff < 7) {
    day = DateFormat('EEEE', lang).format(due);
  } else if (d.year == now.year) {
    day = DateFormat(lang == 'bs' ? 'd. MMM' : 'MMM d', lang).format(due);
  } else {
    day = DateFormat(lang == 'bs' ? 'd. MMM y.' : 'MMM d, y', lang).format(due);
  }
  if (!hasTime) return _cap(day);
  return '${_cap(day)} ${DateFormat.Hm(lang).format(due)}';
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String formatDayHeader(BuildContext context, DateTime day) {
  final lang = context.lang;
  final diff = TaskLogic.dayOf(day).difference(TaskLogic.dayOf(DateTime.now())).inDays;
  if (diff == 0) return context.tr('today');
  if (diff == 1) return context.tr('tomorrow');
  return _cap(DateFormat(lang == 'bs' ? 'EEEE, d. MMMM' : 'EEEE, MMMM d', lang).format(day));
}

String formatDate(BuildContext context, DateTime d) =>
    DateFormat(context.lang == 'bs' ? 'd. MMM y.' : 'MMM d, y', context.lang).format(d);

String formatTime(BuildContext context, DateTime d) => DateFormat.Hm(context.lang).format(d);

Color priorityColor(int p, ColorScheme cs) => switch (p) {
  3 => const Color(0xFFE5484D),
  2 => const Color(0xFFF76B15),
  1 => cs.primary,
  _ => cs.outline,
};

String priorityLabel(BuildContext context, int p) =>
    context.tr(const ['priorityLow', 'priorityMedium', 'priorityHigh', 'priorityUrgent'][p.clamp(0, 3).toInt()]);

String typeLabel(BuildContext context, TaskType t) => context.tr(switch (t) {
  TaskType.single => 'typeSingle',
  TaskType.shared => 'typeShared',
  TaskType.anyone => 'typeAnyone',
});

String recurrenceLabel(BuildContext context, Recurrence r, {int every = 1, List<int> days = const []}) => switch (r) {
  Recurrence.none => context.tr('repeatNone'),
  Recurrence.daily => context.tr('repeatDaily'),
  Recurrence.weekdays => context.tr('repeatWeekdays'),
  Recurrence.weekly => context.tr('repeatWeekly'),
  Recurrence.days =>
    days.isEmpty ? context.tr('repeatWeekly') : context.tr('repeatOnDays', {'days': weekdaysLabel(context, days)}),
  Recurrence.interval => context.tr('repeatEveryN', {'n': '$every'}),
  Recurrence.monthly => context.tr('repeatMonthly'),
};

/// Ponavljanje zadatka kao tekst, npr. "Svakih 3 dana" ili "pon, sri".
String taskRecurrence(BuildContext context, TaskItem t) =>
    recurrenceLabel(context, t.recurrence, every: t.repeatEvery, days: t.repeatDays);

String statusLabel(BuildContext context, TaskStatus s) => context.tr(switch (s) {
  TaskStatus.todo => 'statusTodo',
  TaskStatus.inProgress => 'statusInProgress',
  TaskStatus.done => 'statusDone',
});

String roleLabel(BuildContext context, MemberRole r) => context.tr(switch (r) {
  MemberRole.owner => 'roleOwner',
  MemberRole.admin => 'roleAdmin',
  MemberRole.member => 'roleMember',
});

String activityText(BuildContext context, Activity a) =>
    context.tr('act_${a.action}', {'actor': a.actorName, 'task': a.taskTitle ?? ''});

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.characters.first.toUpperCase();
  return (parts.first.characters.first + parts.last.characters.first).toUpperCase();
}

const appPalette = [
  Color(0xFF0E7C66),
  Color(0xFF3949AB),
  Color(0xFF8E24AA),
  Color(0xFFF4511E),
  Color(0xFF00838F),
  Color(0xFF7CB342),
  Color(0xFFD81B60),
  Color(0xFF6D4C41),
];

Color colorFor(String key) => appPalette[key.hashCode.abs() % appPalette.length];

class MemberAvatar extends StatelessWidget {
  const MemberAvatar({super.key, required this.name, this.radius = 14, this.done = false});

  final String name;
  final double radius;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: name,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: radius * 2,
        height: radius * 2,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done ? cs.primary : colorFor(name),
          border: Border.all(color: cs.surfaceContainerLow, width: 2),
        ),
        child: done
            ? Icon(Icons.check_rounded, size: radius * 1.1, color: cs.onPrimary)
            : Text(
                initials(name),
                style: TextStyle(fontSize: radius * 0.78, color: Colors.white, fontWeight: FontWeight.w700),
              ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.color, this.trailing, this.count, this.padding});

  final String text;
  final Color? color;
  final Widget? trailing;
  final int? count;

  /// Zadano 20 lijevo, kao i ostali sadržaj ekrana.
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = color ?? t.colorScheme.onSurface;
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(20, 26, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Naslov se prelama u drugi red umjesto da se skrati s "...".
          Flexible(
            child: Text(
              text,
              style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: c),
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Text(
              '$count',
              style: t.textTheme.titleMedium?.copyWith(
                color: t.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hero = context.duha.hero;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 32, 32, 120),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Mali "izlazak sunca": krug teme s izlazećim suncem iza ikone.
              SizedBox(
                width: 120,
                height: 120,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [hero.first.withValues(alpha: 0.16), hero.last.withValues(alpha: 0.06)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 20,
                      right: 22,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(color: context.duha.accent, shape: BoxShape.circle),
                      ),
                    ),
                    Icon(icon, size: 48, color: cs.primary),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
              ),
              if (action != null) ...[const SizedBox(height: 22), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Površina za grupu sadržaja.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap, this.padding, this.margin, this.color});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin ?? const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Card(
        color: color,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding ?? const EdgeInsets.all(18), child: child),
        ),
      ),
    );
  }
}

/// Zaglavlje glavnog ekrana: veliki naslov poravnat lijevo.
/// Sa [icon] naslov dobija znak u boji kartice, da se zna gdje ste.
AppBar pageBar(BuildContext context, String title, {List<Widget>? actions, IconData? icon}) {
  final cs = Theme.of(context).colorScheme;
  return AppBar(
    toolbarHeight: 76,
    title: Row(
      children: [
        if (icon != null) ...[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(13)),
            child: Icon(icon, color: cs.primary, size: 22),
          ),
          const SizedBox(width: 12),
        ],
        Flexible(
          child: Text(
            title,
            overflow: TextOverflow.fade,
            softWrap: false,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: cs.onSurface),
          ),
        ),
      ],
    ),
    actions: [...?actions, const SizedBox(width: 8)],
  );
}

/// Animirani krug napretka s tekstom u sredini.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.value, this.size = 56, this.stroke = 6, this.color, this.child});

  final double value;
  final double size;
  final double stroke;
  final Color? color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Stack(
          fit: StackFit.expand,
          alignment: Alignment.center,
          children: [
            CircularProgressIndicator(
              value: v,
              strokeWidth: stroke,
              strokeCap: StrokeCap.round,
              color: c,
              backgroundColor: c.withValues(alpha: 0.14),
            ),
            if (child != null) Center(child: child),
          ],
        ),
      ),
    );
  }
}

/// Dijalog s jednim tekstualnim poljem. Vraća unos ili null.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  String? okLabel,
  TextCapitalization capitalization = TextCapitalization.sentences,
  bool multiline = false,
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: capitalization,
        minLines: 1,
        maxLines: multiline ? 6 : 1,
        keyboardType: multiline ? TextInputType.multiline : null,
        decoration: InputDecoration(labelText: label),
        onSubmitted: multiline ? null : (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(okLabel ?? ctx.tr('save'))),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, String text, {String? okLabel, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(text),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                  foregroundColor: Theme.of(ctx).colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(okLabel ?? ctx.tr('ok')),
        ),
      ],
    ),
  );
  return r == true;
}

/// Izbor boje iz palete.
class ColorChoice extends StatelessWidget {
  const ColorChoice({super.key, required this.value, required this.onChanged, this.colors});

  final int value;
  final ValueChanged<int> onChanged;
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final c in colors ?? appPalette)
          GestureDetector(
            onTap: () => onChanged(c.toARGB32()),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                  color: c.toARGB32() == value ? Theme.of(context).colorScheme.onSurface : Colors.transparent,
                  width: 3,
                ),
              ),
              child: c.toARGB32() == value ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
            ),
          ),
      ],
    );
  }
}

/// Kratko objašnjenje na vrhu ekrana (šta je projekat, cilj, navika).
class IntroText extends StatelessWidget {
  const IntroText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Text(text, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
    );
  }
}

/// Tekst u jednom redu koji se smanji ako nema mjesta (veći font na telefonu,
/// duži prevod), umjesto da se prelomi ili izađe iz okvira.
class FitText extends StatelessWidget {
  const FitText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, style: style, maxLines: 1, softWrap: false),
  );
}

/// Trajanje u minutama kao tekst, npr. "1 h 25 min".
String formatMinutes(BuildContext context, int m) {
  final h = m ~/ 60, r = m % 60;
  if (h == 0) return context.tr('minutes', {'n': '$r'});
  if (r == 0) return context.tr('hours', {'n': '$h'});
  return '${context.tr('hours', {'n': '$h'})} ${context.tr('minutes', {'n': '$r'})}';
}

/// Poziv u projekat preko Vibera, WhatsAppa, e-maila (sistemsko dijeljenje).
/// Ako dijeljenje nije dostupno, tekst se kopira.
Future<void> shareInvite(BuildContext context, Project p, String code) async {
  final text = context.tr('inviteText', {'name': p.name, 'code': code});
  final copied = context.tr('copied');
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await SharePlus.instance.share(ShareParams(text: text, subject: 'Duha'));
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: text));
    messenger?.showSnackBar(SnackBar(content: Text(copied)));
  }
}

/// Razmak lijevo i desno za sadržaj ekrana, isti svugdje.
const pagePadding = 20.0;

/// Znak projekta: emoji (ili ikona) na podlozi boje projekta.
class ProjectBadge extends StatelessWidget {
  const ProjectBadge({super.key, required this.project, this.size = 40});

  final Project project;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Color(project.colorValue);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: project.emoji.isNotEmpty
          ? Text(project.emoji, style: TextStyle(fontSize: size * 0.5))
          : Icon(project.isInbox ? Icons.inbox_rounded : Icons.folder_rounded, color: color, size: size * 0.55),
    );
  }
}

/// Naziv projekta za prikaz (Inbox je uvijek "Inbox" na jeziku aplikacije).
String projectName(BuildContext context, Project p) => p.isInbox ? context.tr('inbox') : p.name;

/// Isto dugme "+" na svim ekranima: gradijent teme, isti oblik i sjena.
class AddFab extends StatelessWidget {
  const AddFab({super.key, required this.onPressed, required this.tooltip, this.heroTag});

  final VoidCallback? onPressed;
  final String tooltip;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final hero = context.duha.hero;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          elevation: 6,
          shadowColor: hero.first.withValues(alpha: 0.5),
          child: Ink(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: hero, begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 32),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mala oznaka svojstva: ikona i tekst (rok, oznaka, procjena...).
class PropertyChip extends StatelessWidget {
  const PropertyChip({super.key, required this.icon, required this.text, this.color, this.onTap, this.leading});

  final IconData icon;
  final String text;
  final Color? color;
  final VoidCallback? onTap;

  /// Umjesto ikone (npr. emoji oznake).
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = color ?? cs.onSurfaceVariant;
    return Material(
      color: c.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              leading ?? Icon(icon, size: 16, color: c),
              const SizedBox(width: 6),
              Flexible(
                child: Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: c)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Procjena trajanja kao kratak tekst ("30 min", "1 h 30 min").
String estimateLabel(BuildContext context, int minutes) => formatMinutes(context, minutes);

/// Podsjetnik kao tekst ("U vrijeme roka", "15 min prije", "1 dan prije").
String reminderLabel(BuildContext context, int minutesBefore) {
  if (minutesBefore == 0) return context.tr('reminderAtTime');
  if (minutesBefore % 1440 == 0) return context.tr('reminderDays', {'n': '${minutesBefore ~/ 1440}'});
  return context.tr('reminderBefore', {'time': formatMinutes(context, minutesBefore)});
}

/// Dvije ikone za izbor prikaza (npr. lista ili ploča), tačno centrirane.
class IconSwitch extends StatelessWidget {
  const IconSwitch({super.key, required this.value, required this.onChanged, required this.off, required this.on});

  final bool value;
  final ValueChanged<bool> onChanged;
  final (IconData, String) off;
  final (IconData, String) on;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget item(bool v, (IconData, String) spec) {
      final selected = value == v;
      return Tooltip(
        message: spec.$2,
        child: Semantics(
          button: true,
          selected: selected,
          label: spec.$2,
          child: Material(
            color: selected ? cs.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => onChanged(v),
              child: SizedBox(
                width: 48,
                height: 36,
                child: Center(child: Icon(spec.$1, size: 20, color: selected ? cs.primary : cs.onSurfaceVariant)),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [item(false, off), item(true, on)]),
    );
  }
}
