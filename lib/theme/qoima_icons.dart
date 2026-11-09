import 'package:flutter/material.dart';

import 'qoima_design.dart';

/// Qoima-ның өз иконкалары — қазақ тұрмысынан: киіз үй, шаңырақ, қоржын,
/// тұмар, қошқар мүйізді сканер. 24×24 тор, жұқа сызық (заманауи line-стиль).
/// Жаңа дизайнда (QTheme.isV2) ғана көрінеді; ескі дизайнда Material иконкасы.
enum QIconKind { yurt, shanyrak, qorzhyn, tumar, scan, store, box, chart, ledger }

class QIcon extends StatelessWidget {
  final QIconKind kind;
  final double size;
  final Color? color;

  /// Белсенді күй — сызық сәл қалыңырақ.
  final bool active;
  const QIcon(this.kind,
      {super.key, this.size = 24, this.color, this.active = false});

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? cInk2;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _QIconPainter(kind, c, active ? 2.1 : 1.7),
      ),
    );
  }
}

/// Навбарға арналған: жаңа дизайнда өз иконкамыз, ескіде — Material.
class QNavIcon extends StatelessWidget {
  final QIconKind kind;
  final IconData fallback;
  final IconData fallbackActive;
  final bool active;
  final Color color;
  final double size;
  const QNavIcon({
    super.key,
    required this.kind,
    required this.fallback,
    required this.fallbackActive,
    required this.active,
    required this.color,
    this.size = 24,
  });

  @override
  Widget build(BuildContext context) => QTheme.isV2
      ? QIcon(kind, size: size, color: color, active: active)
      : Icon(active ? fallbackActive : fallback, color: color, size: size);
}

class _QIconPainter extends CustomPainter {
  final QIconKind kind;
  final Color color;
  final double stroke;
  _QIconPainter(this.kind, this.color, this.stroke);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas.save();
    canvas.scale(s);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    void line(double x1, double y1, double x2, double y2) {
      path
        ..moveTo(x1, y1)
        ..lineTo(x2, y2);
    }

    void diamond(double cx, double cy, double r) {
      path
        ..moveTo(cx, cy - r)
        ..lineTo(cx + r, cy)
        ..lineTo(cx, cy + r)
        ..lineTo(cx - r, cy)
        ..close();
    }

    switch (kind) {
      case QIconKind.yurt: // киіз үй
        line(3.5, 20, 20.5, 20);
        line(5, 20, 5, 13.5);
        line(19, 20, 19, 13.5);
        path
          ..moveTo(4.5, 13.5)
          ..quadraticBezierTo(12, 3, 19.5, 13.5);
        line(10.2, 6.6, 13.8, 6.6);
        path
          ..moveTo(10, 20)
          ..lineTo(10, 15.8)
          ..lineTo(14, 15.8)
          ..lineTo(14, 20);
        line(6.5, 16.5, 8.5, 14.5);
        line(17.5, 16.5, 15.5, 14.5);
      case QIconKind.shanyrak: // шаңырақ (жоғарыдан)
        path
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 8.5))
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 2.6));
        line(12, 3.5, 12, 9.4);
        line(12, 14.6, 12, 20.5);
        line(3.5, 12, 9.4, 12);
        line(14.6, 12, 20.5, 12);
        path
          ..moveTo(6, 6)
          ..quadraticBezierTo(9, 9.2, 10.2, 10.2)
          ..moveTo(18, 6)
          ..quadraticBezierTo(15, 9.2, 13.8, 10.2)
          ..moveTo(6, 18)
          ..quadraticBezierTo(9, 14.8, 10.2, 13.8)
          ..moveTo(18, 18)
          ..quadraticBezierTo(15, 14.8, 13.8, 13.8);
      case QIconKind.qorzhyn: // қоржын
        path
          ..moveTo(4, 9)
          ..lineTo(20, 9)
          ..lineTo(18.4, 19.5)
          ..lineTo(5.6, 19.5)
          ..close()
          ..moveTo(8.5, 9)
          ..lineTo(8.5, 7)
          ..arcToPoint(const Offset(15.5, 7), radius: const Radius.circular(3.5))
          ..lineTo(15.5, 9);
        diamond(12, 14.4, 2.2);
      case QIconKind.tumar: // тұмар + адам
        diamond(12, 6.2, 3.2);
        path
          ..moveTo(5.5, 20)
          ..arcToPoint(const Offset(18.5, 20),
              radius: const Radius.elliptical(6.5, 6.2));
        line(12, 9.4, 12, 12.4);
      case QIconKind.scan: // қошқар мүйізді сканер
        path
          ..moveTo(4, 8.5)
          ..lineTo(4, 6.5)
          ..arcToPoint(const Offset(6.5, 4), radius: const Radius.circular(2.5))
          ..lineTo(8.5, 4)
          ..moveTo(4, 8.5)
          ..quadraticBezierTo(4, 10.1, 5.6, 10.1)
          ..moveTo(20, 8.5)
          ..lineTo(20, 6.5)
          ..arcToPoint(const Offset(17.5, 4),
              radius: const Radius.circular(2.5), clockwise: false)
          ..lineTo(15.5, 4)
          ..moveTo(20, 8.5)
          ..quadraticBezierTo(20, 10.1, 18.4, 10.1)
          ..moveTo(4, 15.5)
          ..lineTo(4, 17.5)
          ..arcToPoint(const Offset(6.5, 20),
              radius: const Radius.circular(2.5), clockwise: false)
          ..lineTo(8.5, 20)
          ..moveTo(4, 15.5)
          ..quadraticBezierTo(4, 13.9, 5.6, 13.9)
          ..moveTo(20, 15.5)
          ..lineTo(20, 17.5)
          ..arcToPoint(const Offset(17.5, 20), radius: const Radius.circular(2.5))
          ..lineTo(15.5, 20)
          ..moveTo(20, 15.5)
          ..quadraticBezierTo(20, 13.9, 18.4, 13.9);
        line(7.5, 12, 16.5, 12);
      case QIconKind.store: // үй-дүкен
        path
          ..moveTo(3, 10.5)
          ..quadraticBezierTo(12, 2.5, 21, 10.5)
          ..moveTo(5, 10)
          ..lineTo(5, 19.5)
          ..lineTo(19, 19.5)
          ..lineTo(19, 10)
          ..moveTo(10, 19.5)
          ..lineTo(10, 14.5)
          ..lineTo(14, 14.5)
          ..lineTo(14, 19.5);
        line(12, 4.6, 12, 3);
      case QIconKind.box: // сандық / қойма
        path
          ..moveTo(12, 3)
          ..lineTo(20, 7.5)
          ..lineTo(20, 16.5)
          ..lineTo(12, 21)
          ..lineTo(4, 16.5)
          ..lineTo(4, 7.5)
          ..close()
          ..moveTo(4, 7.5)
          ..lineTo(12, 12)
          ..lineTo(20, 7.5)
          ..moveTo(10, 9.2)
          ..lineTo(12, 10.3)
          ..lineTo(14, 9.2);
        line(12, 12, 12, 21);
      case QIconKind.chart: // есеп
        line(4, 20, 4, 10);
        line(10, 20, 10, 5);
        line(16, 20, 16, 13);
        line(3, 20, 21, 20);
        diamond(17.5, 9.5, 1.5);
      case QIconKind.ledger: // тізім/тарих — ромб белгілермен
        line(9, 6, 20, 6);
        line(9, 12, 20, 12);
        line(9, 18, 20, 18);
        diamond(4.5, 6, 1.2);
        diamond(4.5, 12, 1.2);
        diamond(4.5, 18, 1.2);
    }
    canvas.drawPath(path, p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _QIconPainter old) =>
      old.kind != kind || old.color != color || old.stroke != stroke;
}
