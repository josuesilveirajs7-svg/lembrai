import 'package:material_ui/material_ui.dart';

/// O ícone do app desenhado em código (mesmo traço do SVG).
class Marca extends StatelessWidget {
  final double tamanho;
  const Marca({super.key, this.tamanho = 96});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(tamanho), painter: _MarcaPainter());
}

class _MarcaPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 512);
    c.drawRRect(
      RRect.fromLTRBR(0, 0, 512, 512, const Radius.circular(116)),
      Paint()..color = const Color(0xFFFF6B57),
    );
    final papel = Paint()..color = const Color(0xFFFFF8EC);
    c.drawRRect(
      RRect.fromLTRBR(110, 116, 402, 340, const Radius.circular(40)),
      papel,
    );
    c.drawPath(
      Path()
        ..moveTo(180, 330)
        ..lineTo(274, 330)
        ..lineTo(262, 340)
        ..lineTo(180, 410)
        ..close(),
      papel,
    );
    c.drawPath(
      Path()
        ..moveTo(186, 232)
        ..lineTo(234, 278)
        ..lineTo(328, 180),
      Paint()
        ..color = const Color(0xFF7A1F3D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 38
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_) => false;
}
