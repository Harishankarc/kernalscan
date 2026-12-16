import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/ks_colors.dart';
import '../domain/selection.dart';

/// Subtle dim outside the guide plus four fine mint corner brackets.
/// [pulse] 0→1 drives a brief success emphasis (scale only when motion is
/// allowed; otherwise a stroke-weight change).
class GuidePainter extends CustomPainter {
  GuidePainter({
    required this.guide,
    required this.pulse,
    required this.reduceMotion,
  });

  final Rect guide;
  final double pulse;
  final bool reduceMotion;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = Paint()..color = const Color(0x52000000);
    final rrect = RRect.fromRectAndRadius(guide, const Radius.circular(14));
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRRect(rrect),
      ),
      dim,
    );

    final t = math.sin(pulse * math.pi); // 0 → 1 → 0
    final scale = reduceMotion ? 1.0 : 1 + 0.035 * t;
    final r = Rect.fromCenter(
      center: guide.center,
      width: guide.width * scale,
      height: guide.height * scale,
    );
    final stroke = Paint()
      ..color = KsColors.mint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 + (reduceMotion ? 2 * t : 1.5 * t)
      ..strokeCap = StrokeCap.round;
    final len = math.min(30.0, r.shortestSide / 4);
    const rad = 14.0;
    void corner(Offset o, double dx, double dy) {
      final path = Path()
        ..moveTo(o.dx, o.dy + dy * len)
        ..lineTo(o.dx, o.dy + dy * rad)
        ..arcToPoint(
          Offset(o.dx + dx * rad, o.dy),
          radius: const Radius.circular(rad),
          clockwise: dx * dy > 0,
        )
        ..lineTo(o.dx + dx * len, o.dy);
      canvas.drawPath(path, stroke);
    }

    corner(r.topLeft, 1, 1);
    corner(r.topRight, -1, 1);
    corner(r.bottomRight, -1, -1);
    corner(r.bottomLeft, 1, -1);
  }

  @override
  bool shouldRepaint(GuidePainter old) =>
      old.guide != guide ||
      old.pulse != pulse ||
      old.reduceMotion != reduceMotion;
}

/// Outlines of the codes currently in view. Codes already counted in the
/// batch get a filled check marker, so state is not conveyed by colour alone.
class CodeOutlinePainter extends CustomPainter {
  CodeOutlinePainter({required this.codes, required this.counted});

  final List<PlacedCode> codes;
  final Set<String> counted;

  @override
  void paint(Canvas canvas, Size size) {
    for (final c in codes) {
      if (c.outline.length < 3) continue;
      final done = counted.contains(c.code.key);
      final path = Path()..addPolygon(c.outline, true);
      canvas.drawPath(
        path,
        Paint()
          ..color = (done ? KsColors.mint : KsColors.white).withValues(
            alpha: 0.18,
          ),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = done ? KsColors.mint : KsColors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
      final b = c.bounds!;
      final m = Offset(b.right, b.top);
      canvas.drawCircle(
        m,
        9,
        Paint()..color = done ? KsColors.mint : KsColors.white,
      );
      final tick = Paint()
        ..color = KsColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      if (done) {
        canvas.drawPath(
          Path()
            ..moveTo(m.dx - 4, m.dy)
            ..lineTo(m.dx - 1, m.dy + 3)
            ..lineTo(m.dx + 4, m.dy - 3),
          tick,
        );
      } else {
        canvas
          ..drawLine(m.translate(-4, 0), m.translate(4, 0), tick)
          ..drawLine(m.translate(0, -4), m.translate(0, 4), tick);
      }
    }
  }

  @override
  bool shouldRepaint(CodeOutlinePainter old) =>
      old.codes != codes || old.counted != counted;
}
