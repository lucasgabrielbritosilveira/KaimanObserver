import 'dart:math' as math;

import 'package:flutter/material.dart';

class StatGauge extends StatelessWidget {
  const StatGauge({
    super.key,
    required this.value,
    required this.label,
    this.size = 82,
    this.progressColor = const Color(0xFF4B82E6),
  });

  final double value;
  final String label;
  final double size;
  final Color progressColor;

  @override
  Widget build(BuildContext context) {
    final normalized = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    final percent = (normalized * 100).round();

    return SizedBox(
      width: size + 10,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: size,
            child: CustomPaint(
              painter: _GaugePainter(
                value: normalized,
                progressColor: progressColor,
                trackColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                strokeWidth: 8,
              ),
              child: Center(
                child: Text(
                  '$percent%',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter({
    required this.value,
    required this.progressColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double value;
  final Color progressColor;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - strokeWidth / 2;

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = trackColor;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2,
      false,
      trackPaint,
    );

    if (value <= 0) return;

    final progressPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = progressColor;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.trackColor != trackColor;
  }
}
