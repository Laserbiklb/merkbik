import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Элементы, которые при следующем появлении на экране должны «выехать»
/// (новая задача, закреплённая заметка, задача, вернувшаяся из «Готово»).
final Set<String> flashIds = {};

/// Плавное сворачивание/разворачивание строки списка.
class Collapsible extends StatelessWidget {
  const Collapsible({super.key, required this.animation, required this.child});
  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return SizeTransition(
      sizeFactor: curved,
      alignment: Alignment.topCenter,
      child: FadeTransition(opacity: curved, child: child),
    );
  }
}

/// Короткий импульс при нажатии: кнопка чуть сжимается, вокруг расходится кольцо.
class PressPulse extends StatefulWidget {
  const PressPulse({super.key, required this.child, required this.color, this.radius = 16});
  final Widget child;
  final Color color;
  final double radius;

  @override
  State<PressPulse> createState() => _PressPulseState();
}

class _PressPulseState extends State<PressPulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _c.forward(from: 0),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = _c.value;
          final active = _c.isAnimating;
          return Transform.scale(
            scale: 1 - 0.1 * math.sin(math.pi * t),
            child: Stack(clipBehavior: Clip.none, children: [
              if (active)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Transform.scale(
                      scale: 1 + 0.5 * t,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(widget.radius),
                          border: Border.all(color: widget.color.withValues(alpha: 0.7 * (1 - t)), width: 2),
                        ),
                      ),
                    ),
                  ),
                ),
              child!,
            ]),
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// Мягкая пульсация (надпись «Всё сделано»).
class Pulsing extends StatefulWidget {
  const Pulsing({super.key, required this.child});
  final Widget child;

  @override
  State<Pulsing> createState() => _PulsingState();
}

class _PulsingState extends State<Pulsing> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(parent: _c, curve: Curves.easeInOut);
    return FadeTransition(
      opacity: Tween(begin: 0.55, end: 1.0).animate(a),
      child: ScaleTransition(scale: Tween(begin: 0.97, end: 1.03).animate(a), child: widget.child),
    );
  }
}

/// Галочка, которая прорисовывается по мере роста [progress] от 0 до 1.
class CheckPainter extends CustomPainter {
  CheckPainter(this.progress, this.color);
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(w * 0.24, h * 0.52)
      ..lineTo(w * 0.44, h * 0.71)
      ..lineTo(w * 0.78, h * 0.31);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress.clamp(0, 1)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.14
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(CheckPainter old) => old.progress != progress || old.color != color;
}

/// Заставка при запуске: логотип «зажигается», как неоновая вывеска.
class Intro extends StatefulWidget {
  const Intro({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<Intro> createState() => _IntroState();
}

class _IntroState extends State<Intro> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  // Мерцание: (момент, яркость)
  static const _flicker = [(0.0, 0.0), (0.08, 0.9), (0.14, 0.15), (0.22, 1.0), (0.3, 0.3), (0.36, 1.0), (0.75, 1.0)];

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _light(double t) {
    for (var i = _flicker.length - 1; i >= 0; i--) {
      if (t >= _flicker[i].$1) return _flicker[i].$2;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        final fade = t < 0.75 ? 1.0 : 1 - (t - 0.75) / 0.25;
        final light = _light(t);
        return IgnorePointer(
          ignoring: t > 0.75,
          child: Opacity(
            opacity: fade,
            child: ColoredBox(
              color: p.bg,
              child: Center(
                child: Transform.scale(
                  scale: 1 + 0.12 * (t > 0.75 ? (t - 0.75) / 0.25 : 0),
                  child: Text(
                    'Merkbik',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontFamily: display,
                      fontWeight: FontWeight.w700,
                      fontSize: 40,
                      decoration: TextDecoration.none,
                      color: Color.lerp(p.border, p.accent, light),
                      shadows: light > 0.5 ? p.textGlow(p.accent) : const [],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Открытие заметки: экран разворачивается из карточки [from] и сворачивается обратно.
Route<T> expandRoute<T>(BuildContext from, WidgetBuilder builder) {
  var alignment = Alignment.center;
  final box = from.findRenderObject();
  if (box is RenderBox && box.hasSize) {
    final screen = MediaQuery.sizeOf(from);
    final c = box.localToGlobal(box.size.center(Offset.zero));
    alignment = Alignment((c.dx / screen.width) * 2 - 1, (c.dy / screen.height) * 2 - 1);
  }
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (context, _, _) => builder(context),
    transitionsBuilder: (context, animation, _, child) {
      final a = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: const Interval(0, 0.6)),
        child: ScaleTransition(scale: Tween(begin: 0.25, end: 1.0).animate(a), alignment: alignment, child: child),
      );
    },
  );
}
