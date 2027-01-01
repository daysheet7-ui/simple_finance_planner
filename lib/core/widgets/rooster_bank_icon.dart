import 'package:flutter/material.dart';

/// Ikon vektor ringan "Celengan Ayam" (pengganti ikon celengan babi bawaan Material).
/// Memakai 1 `Path` unit yang di-cache statis (0 alokasi `Path` per frame, tajam di semua DPI).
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
    final resolvedColor = color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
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

  /// Siluet celengan ayam (jengger + badan + paruh) dalam koordinat ternormalisasi [0..1]
  /// yang dihitung hanya 1x seumur hidup aplikasi (0 alokasi Path saat scroll 120Hz).
  static final Path _unitSilhouette = _buildUnitSilhouette();
  static final Paint _eyePaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.95)
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;

  static Path _buildUnitSilhouette() {
    final p = Path()
      // 1. Jengger ayam (comb) di atas kepala
      ..moveTo(0.56, 0.25)
      ..quadraticBezierTo(0.55, 0.10, 0.64, 0.14)
      ..quadraticBezierTo(0.70, 0.08, 0.75, 0.16)
      ..quadraticBezierTo(0.82, 0.14, 0.80, 0.26)
      ..close()
      // 2. Badan celengan ayam gendut + kepala + ekor naik
      ..moveTo(0.14, 0.36)
      ..quadraticBezierTo(0.24, 0.36, 0.31, 0.44)
      ..quadraticBezierTo(0.45, 0.40, 0.54, 0.31)
      ..quadraticBezierTo(0.62, 0.20, 0.74, 0.24)
      ..quadraticBezierTo(0.84, 0.28, 0.82, 0.40)
      ..quadraticBezierTo(0.80, 0.56, 0.73, 0.67)
      ..quadraticBezierTo(0.54, 0.82, 0.28, 0.75)
      ..quadraticBezierTo(0.14, 0.69, 0.10, 0.50)
      ..quadraticBezierTo(0.08, 0.40, 0.14, 0.36)
      ..close()
      // 3. Paruh ayam di sisi kanan kepala
      ..moveTo(0.80, 0.31)
      ..lineTo(0.93, 0.35)
      ..lineTo(0.80, 0.40)
      ..close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    canvas.save();
    canvas.scale(w, h);
    canvas.drawPath(_unitSilhouette, fillPaint);
    canvas.restore();

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.085).clamp(1.2, 3.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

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

    // 5. Celah koin celengan & titik mata kontras
    final cutPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.90)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.075).clamp(1.1, 2.4)
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawLine(
      Offset(w * 0.37, h * 0.50),
      Offset(w * 0.52, h * 0.49),
      cutPaint,
    );
    canvas.drawCircle(
      Offset(w * 0.72, h * 0.33),
      (w * 0.048).clamp(0.8, 2.2),
      _eyePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RoosterBankPainter oldDelegate) =>
      oldDelegate.color != color;
}
