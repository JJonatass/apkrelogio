import 'package:flutter/material.dart';
import '../../core/cuida_tokens.dart';

/// Linha simples com os últimos valores (mais antigo à esquerda).
class Sparkline extends StatelessWidget {
  final List<double> values;
  const Sparkline(this.values, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 72,
        width: double.infinity,
        child: Semantics(
          label: 'Gráfico dos últimos ${values.length} registros',
          child: CustomPaint(painter: _P(values)),
        ),
      );
}

class _P extends CustomPainter {
  final List<double> v;
  _P(this.v);
  @override
  void paint(Canvas c, Size s) {
    if (v.length < 2) return;
    final lo = v.reduce((a, b) => a < b ? a : b), hi = v.reduce((a, b) => a > b ? a : b);
    final span = (hi - lo) == 0 ? 1 : (hi - lo);
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final x = s.width * i / (v.length - 1);
      final y = s.height - 8 - (s.height - 16) * ((v[i] - lo) / span);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    c.drawPath(path, Paint()..color = Cuida.primary..style = PaintingStyle.stroke..strokeWidth = 3..strokeJoin = StrokeJoin.round);
    final last = Offset(s.width, s.height - 8 - (s.height - 16) * ((v.last - lo) / span));
    c.drawCircle(last, 4.5, Paint()..color = Cuida.primary);
  }

  @override
  bool shouldRepaint(_P o) => o.v != v;
}
