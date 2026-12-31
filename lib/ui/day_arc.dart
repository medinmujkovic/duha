import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import 'palette.dart';

/// Zaglavlje ekrana Danas: nebo u boji teme i sunce koje prelazi luk dana
/// (od 6 do 21 sat), uz pozdrav i napredak za danas.
class DayHeader extends StatefulWidget {
  const DayHeader({
    super.key,
    required this.date,
    required this.greeting,
    required this.progressText,
    required this.progress,
    this.trailing,
    this.clock,
    this.onProgressTap,
  });

  final String date;
  final String greeting;
  final String progressText;
  final double progress;
  final Widget? trailing;

  /// Dodir na napredak otvara statistiku.
  final VoidCallback? onProgressTap;

  /// Za testove i snimke ekrana.
  final DateTime Function()? clock;

  /// Sat za snimke ekrana (ako nije zadan, koristi se stvarno vrijeme).
  static DateTime Function()? debugClock;

  /// Položaj sunca na luku: 0 u 6:00, 1 u 21:00.
  static double dayFraction(DateTime t) {
    final h = t.hour + t.minute / 60;
    return ((h - 6) / 15).clamp(0.0, 1.0);
  }

  @override
  State<DayHeader> createState() => _DayHeaderState();
}

class _DayHeaderState extends State<DayHeader> {
  Timer? _tick;
  late DateTime _now = _read();

  DateTime _read() => (widget.clock ?? DayHeader.debugClock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    // Sunce se pomjera svake minute.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = _read());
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
    final night = _now.hour < 6 || _now.hour >= 21;
    final target = DayHeader.dayFraction(_now);
    final reduce = MediaQuery.of(context).disableAnimations;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(colors: duha.hero, begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 12, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(widget.date, style: tt.labelLarge?.copyWith(color: Colors.white.withValues(alpha: 0.82))),
                ),
                ?widget.trailing,
              ],
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(widget.greeting, style: tt.headlineLarge?.copyWith(color: Colors.white)),
            ),
            // Luk dana u vlastitom pojasu, ispod pozdrava, da ništa ne prekriva.
            Padding(
              padding: const EdgeInsets.only(right: 10, top: 10),
              child: SizedBox(
                height: 64,
                width: double.infinity,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: reduce ? target : 0, end: target),
                  duration: const Duration(milliseconds: 1400),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, _) => CustomPaint(
                    painter: _ArcPainter(t: t, sun: duha.accent, night: night),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    widget.progressText,
                    style: tt.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 12),
                Tooltip(
                  message: context.tr('stats'),
                  child: GestureDetector(
                    onTap: widget.onProgressTap,
                    child: _Ring(value: widget.progress),
                  ),
                ),
                const SizedBox(width: 10),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Luk dana s horizontom i suncem (noću bijeli mjesec na kraju luka).
class _ArcPainter extends CustomPainter {
  _ArcPainter({required this.t, required this.sun, required this.night});

  final double t;
  final Color sun;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    final horizon = size.height - 4;
    const left = 4.0;
    final right = size.width - 4;
    final rect = Rect.fromLTRB(left, horizon - (size.height - 14), right, horizon + (size.height - 14));

    // Trag luka: isprekidan za ostatak dana, pun za pređeni dio.
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Colors.white.withValues(alpha: 0.28);
    const dash = 0.035;
    for (var a = 0.0; a < 1; a += dash * 2) {
      canvas.drawArc(rect, math.pi + a * math.pi, dash * math.pi, false, track);
    }
    final done = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.75);
    canvas.drawArc(rect, math.pi, t * math.pi, false, done);

    // Horizont.
    canvas.drawLine(
      Offset(0, horizon),
      Offset(size.width, horizon),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.18)
        ..strokeWidth = 1,
    );

    final angle = math.pi + t * math.pi;
    final c = Offset(
      rect.center.dx + rect.width / 2 * math.cos(angle),
      rect.center.dy + rect.height / 2 * math.sin(angle),
    );
    if (night) {
      canvas.saveLayer(Rect.fromCircle(center: c, radius: 14), Paint());
      canvas.drawCircle(c, 9, Paint()..color = Colors.white.withValues(alpha: 0.9));
      canvas.drawCircle(c.translate(4, -3), 8, Paint()..blendMode = BlendMode.clear);
      canvas.restore();
      return;
    }
    canvas.drawCircle(c, 26, Paint()..color = sun.withValues(alpha: 0.18));
    canvas.drawCircle(c, 17, Paint()..color = sun.withValues(alpha: 0.32));
    canvas.drawCircle(c, 10, Paint()..color = sun);
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.t != t || old.sun != sun || old.night != night;
}

class _Ring extends StatelessWidget {
  const _Ring({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return SizedBox(
      width: 58,
      height: 58,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: v,
              strokeWidth: 5,
              strokeCap: StrokeCap.round,
              color: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: 0.22),
            ),
            Center(
              child: Text(
                '${(v * 100).round()}%',
                style: tt.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
