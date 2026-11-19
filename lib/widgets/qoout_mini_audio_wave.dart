import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Small decorative sine wave matching the full Islamic radio player.
/// The animation runs only when [playing] is true; when paused it becomes
/// a still center line and consumes no animation frames.
class QooutMiniAudioWave extends StatefulWidget {
  const QooutMiniAudioWave({
    super.key,
    required this.playing,
    required this.color,
  });

  final bool playing;
  final Color color;

  @override
  State<QooutMiniAudioWave> createState() => _QooutMiniAudioWaveState();
}

class _QooutMiniAudioWaveState extends State<QooutMiniAudioWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1850),
  );

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant QooutMiniAudioWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.playing) {
      if (!_wave.isAnimating) _wave.repeat();
    } else {
      _wave.stop();
    }
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          key: const ValueKey('global-audio-sine-wave'),
          width: 29,
          height: 19,
          child: AnimatedBuilder(
            animation: _wave,
            builder: (context, _) => CustomPaint(
              painter: _QooutMiniSinePainter(
                color: widget.color,
                phase: _wave.value,
                active: widget.playing,
              ),
            ),
          ),
        ),
      );
}

class _QooutMiniSinePainter extends CustomPainter {
  const _QooutMiniSinePainter({
    required this.color,
    required this.phase,
    required this.active,
  });

  final Color color;
  final double phase;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final center = size.height / 2;
    final baseline = Paint()
      ..color = color.withValues(alpha: .20)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(0, center), Offset(width, center), baseline);

    // Same multi-layer sine wave and edge fade as the full radio player,
    // at a smaller width, height, and reduced number of sampling points.
    for (var layer = 0; layer < 2; layer++) {
      final path = Path();
      final cycles = 2.3 + layer * .5;
      final amplitude = active ? size.height * (.28 - .06 * layer) : 0.0;
      for (var step = 0; step <= 50; step++) {
        final t = step / 50;
        final envelope = math.pow(math.sin(math.pi * t), 1.5).toDouble();
        final wave = math.sin(2 * math.pi * (cycles * t - phase) + layer * .7);
        final y = center + amplitude * envelope * wave;
        final x = width * t;
        if (step == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      final paint = Paint()
        ..color = color.withValues(alpha: layer == 0 ? 1 : .34)
        ..strokeWidth = layer == 0 ? 1.5 : 1
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _QooutMiniSinePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.phase != phase ||
      oldDelegate.active != active;
}
