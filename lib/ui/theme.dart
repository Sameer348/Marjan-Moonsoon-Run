import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const ink = Color(0xFF10201F), teal = Color(0xFF0E8C86), gold = Color(0xFFF2A71B);
const red = Color(0xFFD9412B), cream = Color(0xFFF6EBD3), leaf = Color(0xFF7FC04A);
const easeOut = Cubic(.23, 1, .32, 1);

TextStyle type(double size, {FontWeight w = FontWeight.w700, Color c = cream, double gap = 0, bool shadow = false}) =>
    TextStyle(fontSize: size, fontWeight: w, color: c, letterSpacing: gap, height: 1.2, decoration: TextDecoration.none,
        shadows: shadow ? const [Shadow(color: Color(0xCC000000), blurRadius: 5, offset: Offset(0, 1))] : null);

/// Scale-on-press wrapper. Hold controls use [onDown]/[onUp], taps use [onTap].
class Press extends StatefulWidget {
  const Press({super.key, required this.label, required this.child, this.onTap, this.onDown, this.onUp});
  final String label;
  final Widget child;
  final VoidCallback? onTap, onDown, onUp;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _on = false;
  void _set(bool v) {
    if (!mounted || _on == v) return; // the finger can outlive the button
    setState(() => _on = v);
    v ? widget.onDown?.call() : widget.onUp?.call();
  }

  @override
  void dispose() {
    if (_on) widget.onUp?.call(); // never leave a pedal stuck down
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true, label: widget.label, onTap: widget.onTap, excludeSemantics: true,
    child: Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap == null ? null : () {
          HapticFeedback.selectionClick();
          widget.onTap!();
        },
        child: AnimatedScale(scale: _on ? .94 : 1, duration: const Duration(milliseconds: 120), curve: easeOut, child: widget.child),
      ),
    ),
  );
}

/// Round on-screen control.
class RoundButton extends StatelessWidget {
  const RoundButton(this.icon, this.label, {super.key, this.size = 56, this.color = ink, this.onTap, this.onDown, this.onUp, this.badge});
  final IconData icon;
  final String label;
  final double size;
  final Color color;
  final VoidCallback? onTap, onDown, onUp;
  final String? badge;
  @override
  Widget build(BuildContext context) => Press(
    label: label, onTap: onTap, onDown: onDown, onUp: onUp,
    child: SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: .62),
            border: Border.all(color: cream.withValues(alpha: .75), width: 2)),
        child: Stack(alignment: Alignment.center, children: [
          Icon(icon, color: cream, size: size * .46),
          if (badge != null) Positioned(bottom: 4, child: Text(badge!, style: type(12, shadow: true))),
        ]),
      ),
    ),
  );
}

class WideButton extends StatelessWidget {
  const WideButton(this.text, this.onTap, {super.key, this.color = teal, this.icon, this.trailing, this.enabled = true});
  final String text;
  final VoidCallback onTap;
  final Color color;
  final IconData? icon;
  final String? trailing;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final fg = color == gold || color == cream ? ink : cream;
    return Opacity(
      opacity: enabled ? 1 : .45,
      child: IgnorePointer(
        ignoring: !enabled,
        child: Press(
          label: trailing == null ? text : '$text, $trailing', onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
            child: Row(children: [
              if (icon != null) ...[Icon(icon, color: fg, size: 20), const SizedBox(width: 10)],
              Expanded(child: Text(text, style: type(16, c: fg))),
              if (trailing != null) Text(trailing!, style: type(15, w: FontWeight.w800, c: fg)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Dark card with a painted truck-panel border.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.width = 460});
  final Widget child;
  final double width;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: width),
    child: CustomPaint(
      foregroundPainter: const TruckTrim(),
      child: Container(
        decoration: BoxDecoration(color: ink.withValues(alpha: .95), borderRadius: BorderRadius.circular(16)),
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
        child: Material(type: MaterialType.transparency, child: child),
      ),
    ),
  );
}

/// A strip of petals and diamonds, like the edge of a painted truck.
class TruckTrim extends CustomPainter {
  const TruckTrim();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16)));
    final p = Paint()..color = red;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 12), p);
    const cols = [gold, cream, teal];
    for (var i = 0; i * 14.0 < size.width; i++) {
      final x = i * 14.0 + 7;
      canvas.drawPath(Path()..moveTo(x, 1.5)..lineTo(x + 5, 6)..lineTo(x, 10.5)..lineTo(x - 5, 6)..close(), p..color = cols[i % 3]);
    }
  }

  @override
  bool shouldRepaint(TruckTrim old) => false;
}

/// Fades and settles a dialog in; still for people who reduce motion.
class Arrive extends StatelessWidget {
  const Arrive({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 240), curve: easeOut,
    child: child,
    builder: (context, t, child) => Opacity(opacity: t,
        child: Transform.scale(scale: MediaQuery.disableAnimationsOf(context) ? 1 : .95 + .05 * t, child: child)),
  );
}
