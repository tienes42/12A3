import 'package:flutter/material.dart';

const reactions = <String, String>{
  'heart': 'Yêu thích',
  'haha': 'Haha',
  'hug': 'Thương',
  'wow': 'Wow',
  'sad': 'Buồn',
};

/// Drawn locally so the same reactions work on devices without an emoji font.
class ReactionIcon extends StatelessWidget {
  const ReactionIcon(this.type, {super.key, required this.size});
  final String type;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: reactions[type] ?? 'Cảm xúc',
    child: CustomPaint(
      size: Size.square(size),
      painter: _ReactionPainter(type),
    ),
  );
}

class _ReactionPainter extends CustomPainter {
  const _ReactionPainter(this.type);
  final String type;

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 32, size.height / 32);
    final dark = Paint()..color = const Color(0xff4c251e);
    final line = Paint()
      ..color = dark.color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.1;
    final red = Paint()..color = const Color(0xfffa3853);
    void heart(double x, double y, double scale) {
      c.save();
      c.translate(x, y);
      c.scale(scale);
      c.drawPath(
        Path()
          ..moveTo(0, 12)
          ..cubicTo(-3, 10, -14, 3, -14, -5)
          ..cubicTo(-14, -13, -5, -16, 0, -9)
          ..cubicTo(5, -16, 14, -13, 14, -5)
          ..cubicTo(14, 3, 3, 10, 0, 12)
          ..close(),
        red,
      );
      c.restore();
    }

    if (type == 'heart') {
      heart(16, 17, 1.08);
      return;
    }
    const face = Rect.fromLTWH(1, 1, 30, 30);
    c.drawOval(
      face,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffffe272), Color(0xffffb325)],
        ).createShader(face),
    );
    for (final x in [10.0, 22.0]) {
      if (type == 'haha') {
        c.drawPath(
          Path()
            ..moveTo(x - 3, 14)
            ..quadraticBezierTo(x, 8, x + 3, 14),
          line,
        );
      } else if (type == 'hug') {
        heart(x, 13, .33);
      } else {
        c.drawOval(
          Rect.fromCenter(center: Offset(x, 13), width: 3.7, height: 5.5),
          dark,
        );
      }
    }
    switch (type) {
      case 'haha':
        c.drawPath(
          Path()
            ..moveTo(7.5, 17)
            ..lineTo(24.5, 17)
            ..cubicTo(24.5, 30, 7.5, 30, 7.5, 17),
          dark,
        );
        c.drawOval(const Rect.fromLTWH(12, 22, 8, 3.7), red);
      case 'wow':
        c.drawOval(const Rect.fromLTWH(12.5, 17, 7, 10), dark);
      case 'sad':
        c.drawPath(
          Path()
            ..moveTo(11.5, 24)
            ..quadraticBezierTo(16, 18, 20.5, 24),
          line,
        );
        c.drawPath(
          Path()
            ..moveTo(25, 16)
            ..cubicTo(15, 29, 35, 29, 25, 16),
          Paint()..color = const Color(0xff399dfb),
        );
      default:
        c.drawPath(
          Path()
            ..moveTo(10.5, 20)
            ..quadraticBezierTo(16, 27, 21.5, 20),
          line,
        );
    }
  }

  @override
  bool shouldRepaint(_ReactionPainter old) => old.type != type;
}
