import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/settings_controller.dart';

/// Kratka proslava (konfete) preko cijelog ekrana, npr. kad se završi
/// zajednički zadatak ili navika dostigne novi niz.
void celebrate(BuildContext context) {
  // Slavlje se može isključiti u postavkama.
  try {
    if (!context.read<SettingsController>().celebrations) return;
  } on ProviderNotFoundException {
    // Bez postavki (npr. u testu dijela ekrana) slavlje ostaje uključeno.
  }
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  if (MediaQuery.maybeDisableAnimationsOf(context) == true) return;
  late OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => _Confetti(onDone: () => entry.remove()));
  overlay.insert(entry);
}

class _Confetti extends StatefulWidget {
  const _Confetti({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _Particle {
  _Particle(Random r, List<Color> colors)
    : x = r.nextDouble(),
      vx = (r.nextDouble() - 0.5) * 0.6,
      vy = -(0.9 + r.nextDouble() * 0.7),
      size = 5 + r.nextDouble() * 6,
      spin = (r.nextDouble() - 0.5) * 12,
      color = colors[r.nextInt(colors.length)],
      round = r.nextBool();

  final double x, vx, vy, size, spin;
  final Color color;
  final bool round;
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();
  late final List<_Particle> _parts;

  @override
  void initState() {
    super.initState();
    final r = Random();
    const colors = [
      Color(0xFF0E7C66),
      Color(0xFFFFB020),
      Color(0xFFE5484D),
      Color(0xFF3E63DD),
      Color(0xFF8E4EC6),
      Color(0xFF30A46C),
    ];
    _parts = List.generate(90, (_) => _Particle(r, colors));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(size: Size.infinite, painter: _ConfettiPainter(_parts, _c.value)),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.parts, this.t);

  final List<_Particle> parts;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final fade = t < 0.75 ? 1.0 : (1 - (t - 0.75) / 0.25);
    for (final p in parts) {
      // Hitac odozdo s gravitacijom.
      final x = (p.x + p.vx * t) * size.width;
      final y = size.height * (1.02 + p.vy * t + 1.25 * t * t);
      paint.color = p.color.withValues(alpha: fade.clamp(0, 1).toDouble());
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * t);
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size / 2, paint);
      } else {
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
