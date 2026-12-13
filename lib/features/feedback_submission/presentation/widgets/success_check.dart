import 'package:flutter/material.dart';

/// Animated success tick.
///
/// Drawn and animated rather than played from a Lottie file: no asset, no
/// extra dependency, and the stroke follows the theme's colours. Honours the
/// platform's reduce-motion setting by drawing the finished tick immediately.
class SuccessCheck extends StatefulWidget {
  const SuccessCheck({this.size = 104, super.key});

  final double size;

  @override
  State<SuccessCheck> createState() => _SuccessCheckState();
}

class _SuccessCheckState extends State<SuccessCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    duration: const Duration(milliseconds: 820),
    vsync: this,
  );

  late final Animation<double> _ring = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.5, curve: Curves.easeOutBack),
  );

  late final Animation<double> _tick = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.35, 1, curve: Curves.easeOutCubic),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      label: 'Report saved',
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return CustomPaint(
              painter: _SuccessPainter(
                ringProgress: _ring.value.clamp(0.0, 1.0),
                tickProgress: _tick.value.clamp(0.0, 1.0),
                ringColor: theme.colorScheme.tertiary,
                fillColor: theme.colorScheme.tertiary.withValues(alpha: 0.12),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SuccessPainter extends CustomPainter {
  const _SuccessPainter({
    required this.ringProgress,
    required this.tickProgress,
    required this.ringColor,
    required this.fillColor,
  });

  final double ringProgress;
  final double tickProgress;
  final Color ringColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.width / 2 - 5;

    canvas.drawCircle(
      centre,
      radius * ringProgress,
      Paint()..color = fillColor,
    );

    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: radius),
      -1.5708,
      6.2832 * ringProgress,
      false,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );

    if (tickProgress <= 0) return;

    // Tick geometry as fractions of the box, so it scales with `size`.
    final start = Offset(size.width * 0.3, size.height * 0.52);
    final knee = Offset(size.width * 0.44, size.height * 0.66);
    final end = Offset(size.width * 0.71, size.height * 0.37);

    final path = Path()..moveTo(start.dx, start.dy);
    final firstLeg = (knee - start).distance;
    final secondLeg = (end - knee).distance;
    final total = firstLeg + secondLeg;
    final drawn = total * tickProgress;

    if (drawn <= firstLeg) {
      final t = firstLeg == 0 ? 1.0 : drawn / firstLeg;
      final point = Offset.lerp(start, knee, t)!;
      path.lineTo(point.dx, point.dy);
    } else {
      path.lineTo(knee.dx, knee.dy);
      final t = secondLeg == 0 ? 1.0 : (drawn - firstLeg) / secondLeg;
      final point = Offset.lerp(knee, end, t)!;
      path.lineTo(point.dx, point.dy);
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.075
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SuccessPainter oldDelegate) =>
      oldDelegate.ringProgress != ringProgress ||
      oldDelegate.tickProgress != tickProgress ||
      oldDelegate.ringColor != ringColor;
}
