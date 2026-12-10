import 'package:flutter/material.dart';

enum AxGlyph {
  conversations,
  back,
  sales,
  calendar,
  wallet,
  megaphone,
  attachment,
  send,
  more,
  search,
  plus,
  clear,
  message,
  manage,
  archive,
  settings,
  alert,
  unknown,
}

class AxHologramIcon extends StatelessWidget {
  const AxHologramIcon(
    this.glyph, {
    required this.color,
    this.size = 21,
    super.key,
  });

  final AxGlyph glyph;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _AxIconPainter(glyph, color),
  );
}

// Lucide 1.17.0, 24-unit paths. See assets/ax_hologram/Lucide-LICENSE.txt.
class _AxIconPainter extends CustomPainter {
  const _AxIconPainter(this.glyph, this.color);

  final AxGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    void line(double x, double y, double toX, double toY) {
      path.moveTo(x, y);
      path.lineTo(toX, toY);
    }

    void arc(
      double dx,
      double dy,
      double r, {
      bool clockwise = true,
      bool large = false,
    }) {
      path.relativeArcToPoint(
        Offset(dx, dy),
        radius: Radius.circular(r),
        clockwise: clockwise,
        largeArc: large,
      );
    }

    void circle(double x, double y, double r) =>
        path.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    switch (glyph) {
      case AxGlyph.conversations:
        path.moveTo(16, 10);
        arc(-2, 2, 2);
        path.lineTo(6.828, 12);
        arc(-1.414, .586, 2, clockwise: false);
        path.relativeLineTo(-2.202, 2.202);
        arc(-1.212, -.502, .71);
        path.lineTo(2, 4);
        arc(2, -2, 2);
        path.relativeLineTo(10, 0);
        arc(2, 2, 2);
        path.close();
        path.moveTo(20, 9);
        arc(2, 2, 2);
        path.relativeLineTo(0, 10.286);
        arc(-1.212, .502, .71);
        path.relativeLineTo(-2.202, -2.202);
        arc(-1.414, -.586, 2, clockwise: false);
        path.lineTo(10, 19);
        arc(-2, -2, 2);
        path.relativeLineTo(0, -1);
      case AxGlyph.back:
        path
          ..moveTo(15, 18)
          ..lineTo(9, 12)
          ..lineTo(15, 6);
      case AxGlyph.sales:
        line(12, 16, 12, 21);
        line(16, 14.639, 16, 21);
        line(20, 10.656, 20, 21);
        path
          ..moveTo(22, 3)
          ..relativeLineTo(-8.646, 8.646);
        arc(-.708, 0, .5);
        path.lineTo(9.354, 8.354);
        arc(-.707, 0, .5, clockwise: false);
        path.lineTo(2, 15);
        line(4, 18.463, 4, 21);
        line(8, 14.656, 8, 21);
      case AxGlyph.calendar:
        line(8, 2, 8, 6);
        line(16, 2, 16, 6);
        path.addRRect(RRect.fromLTRBR(3, 4, 21, 22, const Radius.circular(2)));
        line(3, 10, 21, 10);
        for (final y in [14.0, 18.0]) {
          for (final x in [8.0, 12.0, 16.0]) {
            line(x, y, x + .01, y);
          }
        }
      case AxGlyph.wallet:
        path
          ..moveTo(19, 7)
          ..lineTo(19, 4);
        arc(-1, -1, 1, clockwise: false);
        path.lineTo(5, 3);
        arc(0, 4, 2, clockwise: false);
        path.relativeLineTo(15, 0);
        arc(1, 1, 1);
        path
          ..relativeLineTo(0, 4)
          ..relativeLineTo(-3, 0);
        arc(0, 4, 2, clockwise: false);
        path.relativeLineTo(3, 0);
        arc(1, -1, 1, clockwise: false);
        path.relativeLineTo(0, -2);
        arc(-1, -1, 1, clockwise: false);
        path
          ..moveTo(3, 5)
          ..relativeLineTo(0, 14);
        arc(2, 2, 2, clockwise: false);
        path.relativeLineTo(15, 0);
        arc(1, -1, 1, clockwise: false);
        path.relativeLineTo(0, -4);
      case AxGlyph.megaphone:
        path.moveTo(11, 6);
        arc(8.4, -2.8, 13, clockwise: false);
        arc(1.6, .8, 1);
        path.relativeLineTo(0, 12);
        arc(-1.6, .8, 1);
        arc(-8.4, -2.8, 13, clockwise: false);
        path.lineTo(5, 14);
        arc(-2, -2, 2);
        path.lineTo(3, 8);
        arc(2, -2, 2);
        path.close();
        path.moveTo(6, 14);
        arc(2.4, 7.2, 12, clockwise: false);
        arc(3.2, -2.4, 2, clockwise: false);
        arc(-1.6, -4.8, 8);
        line(8, 6, 8, 14);
      case AxGlyph.attachment:
        path
          ..moveTo(16, 6)
          ..relativeLineTo(-8.414, 8.586);
        arc(2.829, 2.829, 2, clockwise: false);
        path.relativeLineTo(8.414, -8.586);
        arc(-5.657, -5.657, 4, clockwise: false, large: true);
        path.relativeLineTo(-8.379, 8.551);
        arc(8.485, 8.485, 6, clockwise: false, large: true);
        path.relativeLineTo(8.379, -8.551);
      case AxGlyph.send:
        path
          ..moveTo(5, 12)
          ..lineTo(12, 5)
          ..lineTo(19, 12);
        line(12, 19, 12, 5);
      case AxGlyph.more:
        circle(12, 12, 1);
        circle(19, 12, 1);
        circle(5, 12, 1);
      case AxGlyph.search:
        line(21, 21, 16.66, 16.66);
        circle(11, 11, 8);
      case AxGlyph.plus:
        line(5, 12, 19, 12);
        line(12, 5, 12, 19);
      case AxGlyph.clear:
        circle(12, 12, 10);
        line(15, 9, 9, 15);
        line(9, 9, 15, 15);
      case AxGlyph.message:
        path.moveTo(2.992, 16.342);
        arc(.094, 1.167, 2);
        path.relativeLineTo(-1.065, 3.29);
        arc(1.236, 1.168, 1, clockwise: false);
        path.relativeLineTo(3.413, -.998);
        arc(1.099, .092, 2);
        arc(-4.777, -4.719, 10, clockwise: false, large: true);
      case AxGlyph.manage:
        for (final y in [5.0, 12.0, 19.0]) {
          line(13, y, 21, y);
        }
        for (final y in [7.0, 17.0]) {
          path
            ..moveTo(3, y)
            ..relativeLineTo(2, 2)
            ..relativeLineTo(4, -4);
        }
      case AxGlyph.archive:
        path.addRRect(RRect.fromLTRBR(2, 3, 22, 8, const Radius.circular(1)));
        path
          ..moveTo(4, 8)
          ..relativeLineTo(0, 11);
        arc(2, 2, 2, clockwise: false);
        path.relativeLineTo(12, 0);
        arc(2, -2, 2, clockwise: false);
        path.lineTo(20, 8);
        line(10, 12, 14, 12);
      case AxGlyph.settings:
        path.moveTo(9.671, 4.136);
        arc(4.659, 0, 2.34);
        arc(3.319, 1.915, 2.34, clockwise: false);
        arc(2.33, 4.033, 2.34);
        arc(0, 3.831, 2.34, clockwise: false);
        arc(-2.33, 4.033, 2.34);
        arc(-3.319, 1.915, 2.34, clockwise: false);
        arc(-4.659, 0, 2.34);
        arc(-3.32, -1.915, 2.34, clockwise: false);
        arc(-2.33, -4.033, 2.34);
        arc(0, -3.831, 2.34, clockwise: false);
        path.arcToPoint(
          const Offset(6.35, 6.051),
          radius: const Radius.circular(2.34),
        );
        arc(3.319, -1.915, 2.34, clockwise: false);
        circle(12, 12, 3);
      case AxGlyph.alert:
        circle(12, 12, 10);
        line(12, 8, 12, 12);
        line(12, 16, 12.01, 16);
      case AxGlyph.unknown:
        circle(12, 12, 10);
        path.moveTo(9.09, 9);
        arc(5.83, 1, 3);
        path.relativeCubicTo(0, 2, -3, 3, -3, 3);
        line(12, 17, 12.01, 17);
    }
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AxIconPainter oldDelegate) =>
      glyph != oldDelegate.glyph || color != oldDelegate.color;
}
