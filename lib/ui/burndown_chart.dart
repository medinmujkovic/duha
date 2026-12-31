import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../logic/sprint_logic.dart';

/// Grafikon napretka sprinta: idealna linija i stvarni preostali zadaci.
class BurndownChart extends StatelessWidget {
  const BurndownChart({super.key, required this.ideal, required this.actual});

  final List<BurnPoint> ideal;
  final List<BurnPoint> actual;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 160,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => CustomPaint(
              size: Size.infinite,
              painter: _BurnPainter(
                ideal: ideal,
                actual: actual,
                t: t,
                line: cs.primary,
                idealColor: cs.outline,
                grid: cs.outlineVariant.withValues(alpha: 0.5),
                label: tt.labelSmall!.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _Legend(color: cs.primary, text: context.tr('actual')),
            const SizedBox(width: 16),
            _Legend(color: cs.outline, text: context.tr('ideal'), dashed: true),
          ],
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text, this.dashed = false});

  final Color color;
  final String text;
  final bool dashed;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 16,
        height: 3,
        decoration: BoxDecoration(
          color: dashed ? null : color,
          borderRadius: BorderRadius.circular(2),
          border: dashed ? Border.all(color: color) : null,
        ),
      ),
      const SizedBox(width: 6),
      Text(text, style: Theme.of(context).textTheme.labelSmall),
    ],
  );
}

class _BurnPainter extends CustomPainter {
  _BurnPainter({
    required this.ideal,
    required this.actual,
    required this.t,
    required this.line,
    required this.idealColor,
    required this.grid,
    required this.label,
  });

  final List<BurnPoint> ideal, actual;
  final double t;
  final Color line, idealColor, grid;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    if (ideal.isEmpty) return;
    final maxY = max(1.0, ideal.first.remaining);
    const left = 26.0, bottom = 18.0;
    final w = size.width - left, h = size.height - bottom;
    final n = max(1, ideal.length - 1);
    Offset pos(int i, double v) => Offset(left + w * i / n, h * (1 - v / maxY));

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var k = 0; k <= 4; k++) {
      final y = h * k / 4;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(text: (maxY * (1 - k / 4)).round().toString(), style: label),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    // Idealna linija (isprekidana)
    final ip = Paint()
      ..color = idealColor
      ..strokeWidth = 1.6;
    final a = pos(0, ideal.first.remaining), b = pos(n, 0);
    const dash = 6.0;
    final total = (b - a).distance;
    for (var d = 0.0; d < total; d += dash * 2) {
      final p1 = Offset.lerp(a, b, d / total)!;
      final p2 = Offset.lerp(a, b, min(1, (d + dash) / total))!;
      canvas.drawLine(p1, p2, ip);
    }

    if (actual.isEmpty) return;
    final path = Path()..moveTo(pos(0, actual.first.remaining).dx, pos(0, actual.first.remaining).dy);
    final visible = max(1, (actual.length * t).ceil());
    for (var i = 1; i < visible; i++) {
      final p = pos(i, actual[i].remaining);
      path.lineTo(p.dx, p.dy);
    }
    final fill = Path.from(path)
      ..lineTo(pos(visible - 1, 0).dx, h)
      ..lineTo(left, h)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [line.withValues(alpha: 0.25), line.withValues(alpha: 0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, h)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final last = pos(visible - 1, actual[visible - 1].remaining);
    canvas.drawCircle(last, 5, Paint()..color = line);
    canvas.drawCircle(last, 2.5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_BurnPainter old) => old.t != t || old.actual != actual || old.ideal != ideal;
}
