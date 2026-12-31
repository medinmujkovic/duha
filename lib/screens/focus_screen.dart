import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/task.dart';
import '../services/app_data.dart';
import '../ui/helpers.dart';
import '../ui/palette.dart';

/// Fokus režim (Pomodoro): 25 minuta rada, 5 minuta pauze, a nakon četiri
/// kruga 15 minuta duže pauze. Minute rada se upisuju na zadatak.
class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key, required this.task});

  final TaskItem task;

  static const work = 25, shortBreak = 5, longBreak = 15;

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

enum _Phase { work, rest }

class _FocusScreenState extends State<FocusScreen> {
  _Phase _phase = _Phase.work;
  int _round = 1;

  /// Kraj tekućeg perioda; vrijeme se računa prema satu, pa tajmer ostaje
  /// tačan i kad aplikacija nakratko ode u pozadinu.
  DateTime? _endsAt;
  Duration _left = const Duration(minutes: FocusScreen.work);
  Timer? _tick;
  int _savedMinutes = 0;
  DateTime? _workStarted;

  Duration get _length => Duration(
    minutes: _phase == _Phase.work
        ? FocusScreen.work
        : (_round % 4 == 0 ? FocusScreen.longBreak : FocusScreen.shortBreak),
  );

  bool get _running => _endsAt != null;

  void _start() {
    HapticFeedback.mediumImpact();
    setState(() {
      _endsAt = DateTime.now().add(_left);
      if (_phase == _Phase.work) _workStarted ??= DateTime.now();
    });
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _update());
  }

  void _pause() {
    _tick?.cancel();
    setState(() {
      _left = _endsAt!.difference(DateTime.now());
      _endsAt = null;
    });
  }

  void _update() {
    if (!mounted || _endsAt == null) return;
    final left = _endsAt!.difference(DateTime.now());
    if (left <= Duration.zero) {
      _finishPhase();
    } else {
      setState(() => _left = left);
    }
  }

  void _finishPhase() {
    _tick?.cancel();
    HapticFeedback.heavyImpact();
    if (_phase == _Phase.work) {
      _save(FocusScreen.work);
      _phase = _Phase.rest;
    } else {
      _phase = _Phase.work;
      _round++;
    }
    setState(() {
      _endsAt = null;
      _workStarted = null;
      _left = _length;
    });
    SystemSound.play(SystemSoundType.alert);
  }

  void _skip() {
    if (_phase == _Phase.work && _workStarted != null) {
      // Prekinut rad se ipak računa, po minutama.
      final worked = (_length - _left).inMinutes;
      if (worked >= 1) _save(worked);
    }
    _tick?.cancel();
    setState(() {
      _phase = _phase == _Phase.work ? _Phase.rest : _Phase.work;
      if (_phase == _Phase.work) _round++;
      _endsAt = null;
      _workStarted = null;
      _left = _length;
    });
  }

  void _save(int minutes) {
    _savedMinutes += minutes;
    final data = context.read<AppData>();
    data.repo.addFocus(widget.task, minutes, uid: data.uid).catchError((Object e) {
      if (mounted) showSnack(context, friendlyError(context.lang, e));
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final duha = context.duha;
    final work = _phase == _Phase.work;
    final total = _length.inMilliseconds;
    final progress = total == 0 ? 0.0 : 1 - _left.inMilliseconds / total;
    final mm = _left.inMinutes.toString().padLeft(2, '0');
    final ss = (_left.inSeconds % 60).toString().padLeft(2, '0');
    final colors = work ? duha.hero : [duha.hero.last, duha.accent];

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        // Izlazak usred rada: sačuvaj odrađene minute.
        if (didPop && work && _workStarted != null) {
          final worked = (_length - (_running ? _endsAt!.difference(DateTime.now()) : _left)).inMinutes;
          if (worked >= 1) {
            final data = context.read<AppData>();
            data.repo.addFocus(widget.task, worked, uid: data.uid).ignore();
          }
        }
      },
      child: Scaffold(
        body: AnimatedContainer(
          duration: const Duration(milliseconds: 600),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: context.tr('close'),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(right: 20),
                      child: Text(
                        context.tr('focusRound', {'n': '$_round'}),
                        style: tt.labelLarge?.copyWith(color: Colors.white70),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
                  child: Text(
                    widget.task.title,
                    textAlign: TextAlign.center,
                    style: tt.headlineSmall?.copyWith(color: Colors.white),
                  ),
                ),
                const SizedBox(height: 6),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    context.tr(work ? 'focusWork' : 'focusBreak'),
                    key: ValueKey(work),
                    style: tt.titleMedium?.copyWith(color: Colors.white70),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final size = math.min(c.maxWidth * 0.78, c.maxHeight * 0.9).clamp(160.0, 340.0);
                        return SizedBox(
                          width: size,
                          height: size,
                          child: CustomPaint(
                            painter: _DialPainter(progress: progress.clamp(0, 1).toDouble(), sun: duha.accent),
                            child: Center(
                              child: FittedBox(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    '$mm:$ss',
                                    style: tt.displaySmall?.copyWith(
                                      color: Colors.white,
                                      fontSize: 64,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: context.tr('focusSkip'),
                        iconSize: 28,
                        onPressed: _skip,
                        icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                      ),
                      const SizedBox(width: 20),
                      SizedBox(
                        width: 84,
                        height: 84,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            shape: const CircleBorder(),
                            backgroundColor: Colors.white,
                            foregroundColor: colors.first,
                            padding: EdgeInsets.zero,
                          ),
                          onPressed: _running ? _pause : _start,
                          child: Icon(_running ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 44),
                        ),
                      ),
                      const SizedBox(width: 68),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                  child: Text(
                    context.tr('focusSaved', {
                      'time': formatMinutes(context, widget.task.focusMinutes + _savedMinutes),
                    }),
                    style: tt.bodyMedium?.copyWith(color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Brojčanik: tanki krug i sunce koje ga obilazi kako vrijeme teče.
class _DialPainter extends CustomPainter {
  _DialPainter({required this.progress, required this.sun});

  final double progress;
  final Color sun;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 14;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = Colors.white.withValues(alpha: 0.2),
    );
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      progress * 2 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );
    final a = -math.pi / 2 + progress * 2 * math.pi;
    final p = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
    canvas.drawCircle(p, 18, Paint()..color = sun.withValues(alpha: 0.3));
    canvas.drawCircle(p, 10, Paint()..color = sun);
  }

  @override
  bool shouldRepaint(_DialPainter old) => old.progress != progress || old.sun != sun;
}
