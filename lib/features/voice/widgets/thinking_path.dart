import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A small, scalable vector path animation for the assistant's working state.
class ThinkingPath extends StatefulWidget {
  const ThinkingPath({super.key});

  @override
  State<ThinkingPath> createState() => _ThinkingPathState();
}

class _ThinkingPathState extends State<ThinkingPath>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => CustomPaint(
      size: const Size(54, 28),
      painter: _ThinkingPainter(
        progress: _controller.value,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

class _ThinkingPainter extends CustomPainter {
  const _ThinkingPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (var i = 0; i <= 48; i++) {
      final x = size.width * i / 48;
      final envelope = math.sin(math.pi * i / 48);
      final y =
          size.height / 2 +
          envelope * 7 * math.sin(i / 5 - progress * math.pi * 2);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    final x = size.width * progress;
    canvas.drawCircle(Offset(x, size.height / 2), 3, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ThinkingPainter oldDelegate) =>
      progress != oldDelegate.progress || color != oldDelegate.color;
}
