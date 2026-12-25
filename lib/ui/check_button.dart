import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Okrugla kvačica s animacijom (lagani "skok" i popunjavanje).
/// Kod zajedničkog zadatka oko kruga se crta napredak dijelova.
class CheckButton extends StatefulWidget {
  const CheckButton({
    super.key,
    required this.checked,
    required this.color,
    required this.onTap,
    this.progress,
    this.size = 26,
    this.semanticLabel,
  });

  final bool checked;
  final Color color;
  final VoidCallback onTap;
  final double? progress;
  final double size;
  final String? semanticLabel;

  @override
  State<CheckButton> createState() => _CheckButtonState();
}

class _CheckButtonState extends State<CheckButton> with SingleTickerProviderStateMixin {
  late final AnimationController _pop =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 320));

  @override
  void didUpdateWidget(CheckButton old) {
    super.didUpdateWidget(old);
    if (widget.checked && !old.checked) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final inner = widget.progress != null ? s * 0.72 : s;
    return Semantics(
      button: true,
      checked: widget.checked,
      label: widget.semanticLabel,
      child: InkResponse(
        radius: s,
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: SizedBox(
          width: s + 18,
          height: s + 18,
          child: Center(
            child: AnimatedBuilder(
              animation: _pop,
              builder: (context, child) {
                final v = _pop.value;
                final scale = 1 + 0.25 * (v < 0.5 ? v * 2 : (1 - v) * 2);
                return Transform.scale(scale: scale, child: child);
              },
              child: SizedBox(
                width: s,
                height: s,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (widget.progress != null)
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: widget.progress!),
                        duration: const Duration(milliseconds: 500),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: v,
                            strokeWidth: 2.6,
                            strokeCap: StrokeCap.round,
                            color: widget.color,
                            backgroundColor: widget.color.withValues(alpha: 0.18),
                          ),
                        ),
                      ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      width: inner,
                      height: inner,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.checked ? widget.color : Colors.transparent,
                        border: Border.all(color: widget.color, width: 2),
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                        child: widget.checked
                            ? Icon(Icons.check_rounded,
                                key: const ValueKey(1), size: inner * 0.68, color: Colors.white)
                            : const SizedBox(key: ValueKey(0)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
