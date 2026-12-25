import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../logic/task_logic.dart';
import '../models/space.dart';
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
    return AppStrings.of(lang, 'errAuth', {'msg': e.message ?? e.code});
  }
  if (e is FirebaseException && e.code == 'permission-denied') {
    return AppStrings.of(lang, 'notAllowed');
  }
  final msg = e is FirebaseException ? (e.message ?? e.code) : e.toString();
  return AppStrings.of(lang, 'error', {'msg': msg});
}

void showSnack(BuildContext context, String text, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), action: action));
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

String priorityLabel(BuildContext context, int p) => context.tr(const [
      'priorityLow',
      'priorityMedium',
      'priorityHigh',
      'priorityUrgent',
    ][p.clamp(0, 3).toInt()]);

String typeLabel(BuildContext context, TaskType t) => context.tr(switch (t) {
      TaskType.single => 'typeSingle',
      TaskType.shared => 'typeShared',
      TaskType.anyone => 'typeAnyone',
    });

String recurrenceLabel(BuildContext context, Recurrence r) => context.tr(switch (r) {
      Recurrence.none => 'repeatNone',
      Recurrence.daily => 'repeatDaily',
      Recurrence.weekly => 'repeatWeekly',
      Recurrence.monthly => 'repeatMonthly',
    });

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
                style: TextStyle(
                  fontSize: radius * 0.78,
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.color, this.trailing, this.count});

  final String text;
  final Color? color;
  final Widget? trailing;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = color ?? t.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 16, 8),
      child: Row(
        children: [
          Text(
            text,
            style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: c),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('$count',
                  style: t.textTheme.labelSmall?.copyWith(color: c, fontWeight: FontWeight.w700)),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [cs.primaryContainer, cs.tertiaryContainer],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Icon(icon, size: 40, color: cs.onPrimaryContainer),
              ),
              const SizedBox(height: 18),
              Text(text,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: cs.onSurfaceVariant)),
              if (action != null) ...[const SizedBox(height: 18), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartica sa zaobljenim ivicama i suptilnim okvirom.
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
      padding: margin ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Card(
        color: color,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding ?? const EdgeInsets.all(16), child: child),
        ),
      ),
    );
  }
}

/// Animirani krug napretka s tekstom u sredini.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    this.size = 56,
    this.stroke = 6,
    this.color,
    this.child,
  });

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
        decoration: InputDecoration(labelText: label),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('cancel'))),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: Text(okLabel ?? ctx.tr('save')),
        ),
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
                  foregroundColor: Theme.of(ctx).colorScheme.onError)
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
