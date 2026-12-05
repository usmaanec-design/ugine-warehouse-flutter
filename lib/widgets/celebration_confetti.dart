import 'dart:math';
import 'package:flutter/material.dart';

class CelebrationConfetti {
  CelebrationConfetti._();

  /// Fires a festive party confetti & ribbon burst across the whole screen.
  static void show(BuildContext context) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ConfettiOverlayWidget(
        onComplete: () {
          if (entry.mounted) entry.remove();
        },
      ),
    );
    overlay.insert(entry);
  }
}

class _Particle {
  final double startX; // 0..1 normalized
  final double startY;
  final double vx;
  final double vy;
  final double gravity;
  final double size;
  final double rotSpeed;
  final double phase;
  final Color color;
  final bool isRibbon;

  const _Particle({
    required this.startX,
    required this.startY,
    required this.vx,
    required this.vy,
    required this.gravity,
    required this.size,
    required this.rotSpeed,
    required this.phase,
    required this.color,
    required this.isRibbon,
  });
}

class _ConfettiOverlayWidget extends StatefulWidget {
  final VoidCallback onComplete;

  const _ConfettiOverlayWidget({required this.onComplete});

  @override
  State<_ConfettiOverlayWidget> createState() => _ConfettiOverlayWidgetState();
}

class _ConfettiOverlayWidgetState extends State<_ConfettiOverlayWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<_Particle> _particles;

  static const _colors = [
    Color(0xFFF97316), // Vibrant Orange
    Color(0xFF10B981), // Emerald
    Color(0xFF3B82F6), // Royal Blue
    Color(0xFFF59E0B), // Gold
    Color(0xFFEC4899), // Pink
    Color(0xFF8B5CF6), // Purple
    Color(0xFFEF4444), // Red
    Color(0xFF14B8A6), // Teal
  ];

  @override
  void initState() {
    super.initState();
    final rng = Random();
    _particles = List.generate(95, (i) {
      final fromLeft = i % 3 == 0;
      final fromRight = i % 3 == 1;
      final sx = fromLeft
          ? 0.05 + rng.nextDouble() * 0.25
          : (fromRight
              ? 0.70 + rng.nextDouble() * 0.25
              : 0.20 + rng.nextDouble() * 0.60);
      return _Particle(
        startX: sx,
        startY: -0.05 - rng.nextDouble() * 0.18,
        vx: (rng.nextDouble() - 0.5) * 0.45,
        vy: 0.35 + rng.nextDouble() * 0.55,
        gravity: 0.55 + rng.nextDouble() * 0.45,
        size: 7 + rng.nextDouble() * 8,
        rotSpeed: (rng.nextDouble() - 0.5) * 14,
        phase: rng.nextDouble() * pi * 2,
        color: _colors[rng.nextInt(_colors.length)],
        isRibbon: rng.nextBool(),
      );
    });

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onComplete();
        }
      });
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) => CustomPaint(
          size: MediaQuery.sizeOf(context),
          painter: _ConfettiPainter(
            particles: _particles,
            progress: _ctrl.value,
          ),
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final List<_Particle> particles;
  final double progress;

  _ConfettiPainter({required this.particles, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress;
    final fade = t > 0.75 ? (1.0 - (t - 0.75) / 0.25).clamp(0.0, 1.0) : 1.0;

    for (final p in particles) {
      final sway = sin(t * 10 + p.phase) * 0.025;
      final x = (p.startX + p.vx * t + sway) * size.width;
      final y = (p.startY + p.vy * t + 0.5 * p.gravity * t * t) * size.height;
      if (y > size.height + 30) continue;

      final paint = Paint()..color = p.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rotSpeed * t + p.phase);

      final flipScale = cos(t * 12 + p.phase).abs().clamp(0.25, 1.0);
      canvas.scale(1.0, flipScale);

      if (p.isRibbon) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: p.size * 1.9,
              height: p.size * 0.55,
            ),
            const Radius.circular(3),
          ),
          paint,
        );
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: p.size,
              height: p.size,
            ),
            const Radius.circular(2),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
