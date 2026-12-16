import 'package:flutter/material.dart';

/// Ikon vektor ringan "Celengan Ayam" (pengganti ikon celengan babi bawaan Material).
/// Digambar langsung lewat Canvas (0 asset bitmap, 0 lag, tajam di semua ukuran DPI).
class RoosterBankIcon extends StatelessWidget {
  const RoosterBankIcon({
    super.key,
    this.size = 22,
    this.color,
  });

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolvedColor =
        color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RoosterBankPainter(color: resolvedColor),
      ),
    );
  }
}

class _RoosterBankPainter extends CustomPainter {
  const _RoosterBankPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.085).clamp(1.2, 3.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // 1. Jengger ayam (comb) di atas kepala (kanan atas)
    final comb = Path()
      ..moveTo(w * 0.56, h * 0.25)
      ..quadraticBezierTo(w * 0.55, h * 0.10, w * 0.64, h * 0.14)
      ..quadraticBezierTo(w * 0.70, h * 0.08, w * 0.75, h * 0.16)
      ..quadraticBezierTo(w * 0.82, h * 0.14, w * 0.80, h * 0.26)
      ..close();
    canvas.drawPath(comb, fillPaint);

    // 2. Badan celengan ayam gendut + kepala + ekor naik (kiri)
    final body = Path()
      // Mulai dari ekor kiri atas
      ..moveTo(w * 0.14, h * 0.36)
      // Lengkungan ekor ke punggung
      ..quadraticBezierTo(w * 0.24, h * 0.36, w * 0.31, h * 0.44)
      // Punggung ke leher
      ..quadraticBezierTo(w * 0.45, h * 0.40, w * 0.54, h * 0.31)
      // Kepala bulat (kanan atas)
      ..quadraticBezierTo(w * 0.62, h * 0.20, w * 0.74, h * 0.24)
      ..quadraticBezierTo(w * 0.84, h * 0.28, w * 0.82, h * 0.40)
      // Dada bulat
      ..quadraticBezierTo(w * 0.80, h * 0.56, w * 0.73, h * 0.67)
      // Perut celengan penuh
      ..quadraticBezierTo(w * 0.54, h * 0.82, w * 0.28, h * 0.75)
      // Ekor bawah ke atas
      ..quadraticBezierTo(w * 0.14, h * 0.69, w * 0.10, h * 0.50)
      ..quadraticBezierTo(w * 0.08, h * 0.40, w * 0.14, h * 0.36)
      ..close();
    canvas.drawPath(body, fillPaint);

    // 3. Paruh ayam di sisi kanan kepala
    final beak = Path()
      ..moveTo(w * 0.80, h * 0.31)
      ..lineTo(w * 0.93, h * 0.35)
      ..lineTo(w * 0.80, h * 0.40)
      ..close();
    canvas.drawPath(beak, fillPaint);

    // 4. Dua kaki celengan di bawah
    canvas.drawLine(
      Offset(w * 0.38, h * 0.75),
      Offset(w * 0.36, h * 0.89),
      strokePaint,
    );
    canvas.drawLine(
      Offset(w * 0.32, h * 0.89),
      Offset(w * 0.42, h * 0.89),
      strokePaint,
    );
    canvas.drawLine(
      Offset(w * 0.58, h * 0.76),
      Offset(w * 0.60, h * 0.89),
      strokePaint,
    );
    canvas.drawLine(
      Offset(w * 0.55, h * 0.89),
      Offset(w * 0.66, h * 0.89),
      strokePaint,
    );

    // 5. Celah koin celengan (coin slot) & titik mata kontras
    final cutPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.90)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.075).clamp(1.1, 2.4)
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    // Celah koin di punggung
    canvas.drawLine(
      Offset(w * 0.37, h * 0.50),
      Offset(w * 0.52, h * 0.49),
      cutPaint,
    );
    // Mata kecil
    canvas.drawCircle(
      Offset(w * 0.72, h * 0.33),
      (w * 0.048).clamp(0.8, 2.2),
      Paint()..color = Colors.white.withValues(alpha: 0.95),
    );
  }

  @override
  bool shouldRepaint(covariant _RoosterBankPainter oldDelegate) =>
      oldDelegate.color != color;
}
