import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/widgets/ax_robot_flight.dart';

class AxHologramScene extends StatelessWidget {
  const AxHologramScene({required this.waypoint, super.key});

  final AxRobotWaypoint waypoint;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const RepaintBoundary(child: CustomPaint(painter: _ProjectionPainter())),
      FractionallySizedBox(
        widthFactor: .72,
        heightFactor: .85,
        alignment: const Alignment(0, -.59),
        child: AxRobotAnchor(waypoint, interactive: true),
      ),
    ],
  );
}

class _ProjectionPainter extends CustomPainter {
  const _ProjectionPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final center = Offset(size.width * .5, size.height * .49);
    final stage = Offset(size.width * .5, size.height * .81);
    final r = size.height * .39;
    final paint = Paint();

    canvas.drawRect(
      bounds,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF06132C), Color(0xFF040D22), Color(0xFF061B35)],
        ).createShader(bounds),
    );
    canvas.drawRect(
      bounds,
      paint
        ..shader = const RadialGradient(
          center: Alignment(0, .2),
          radius: .57,
          colors: [Color(0xCC10396F), Color(0x4429639A), Color(0x0029639A)],
          stops: [0, .45, 1],
        ).createShader(bounds),
    );
    paint.shader = null;

    // Fine circuit lines stay dim behind the character's silhouette.
    final spacing = size.height / 17;
    paint
      ..color = const Color(0x152D91D9)
      ..strokeWidth = .50;
    for (double x = 0; x <= size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }

    void ring(
      double radius,
      double start,
      double sweep,
      Color color,
      double width,
    ) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }

    ring(r * 1.15, 3.10, 3.35, const Color(0x402982D6), .85);
    ring(r * 1.11, 3.25, 2.92, const Color(0x71215EAE), 1);
    ring(r * 1.05, 3.55, 2.46, const Color(0x883277DA), .90);
    ring(r * 1.15, 3.55, .63, const Color(0xCF2BCEFD), 2.2);
    ring(r * 1.15, 5.21, .79, const Color(0xCF51BDF9), 2.2);
    ring(r * 1.05, -.27, .48, const Color(0xC257CFFF), 1.2);

    for (var i = 0; i <= 64; i++) {
      final angle = 3.18 + i * .046;
      final along = Offset(math.cos(angle), math.sin(angle));
      final outer = center + along * (r * .99);
      final inner = center + along * (r * (i % 8 == 0 ? .90 : .955));
      canvas.drawLine(
        inner,
        outer,
        paint
          ..color = i % 8 == 0
              ? const Color(0x9B37CFFF)
              : const Color(0x574889D2)
          ..strokeWidth = .72,
      );
    }

    final lightField = Rect.fromCenter(
      center: stage,
      width: size.width * .94,
      height: size.height * .29,
    );
    canvas.drawOval(lightField, Paint()..shader = uiGlow(lightField));
    for (final (width, height, color) in const [
      (.62, .152, Color(0xCC008DBD)),
      (.57, .121, Color(0xCC37DFFF)),
      (.49, .094, Color(0xAA168BB7)),
      (.36, .075, Color(0xDE38CDED)),
      (.26, .048, Color(0xAB85F4FF)),
    ]) {
      final ellipse = Rect.fromCenter(
        center: stage,
        width: size.width * width,
        height: size.height * height,
      );
      canvas.drawOval(
        ellipse,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
          ..color = color,
      );
      canvas.drawOval(
        ellipse,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..color = color,
      );
    }

    final cone = Path()
      ..moveTo(stage.dx - size.width * .072, center.dy)
      ..lineTo(stage.dx - size.width * .153, stage.dy)
      ..quadraticBezierTo(
        stage.dx,
        stage.dy + size.height * .04,
        stage.dx + size.width * .153,
        stage.dy,
      )
      ..lineTo(stage.dx + size.width * .072, center.dy)
      ..close();
    canvas.drawPath(
      cone,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0x5346E1FF), Color(0x24339BD5), Color(0x002468BD)],
          stops: [0, .62, 1],
        ).createShader(cone.getBounds()),
    );
  }

  Shader uiGlow(Rect ellipse) => const RadialGradient(
    colors: [Color(0xB721B6EE), Color(0x431780BB), Color(0x00146DC5)],
    stops: [0, .39, 1],
    radius: .63,
  ).createShader(ellipse);

  @override
  bool shouldRepaint(_ProjectionPainter oldDelegate) => false;
}
