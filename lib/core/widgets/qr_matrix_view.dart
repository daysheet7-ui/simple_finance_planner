import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

/// Widget ringan berpresisi tinggi untuk merender QRIS (`qr_string` dari Lynk.id Open API)
/// tanpa menambah dependency eksternal (memakai `package:qr` yang sudah ada di proyek).
class QrMatrixView extends StatelessWidget {
  const QrMatrixView({
    super.key,
    required this.data,
    this.size = 216,
    this.foregroundColor = const Color(0xFF0A2422),
    this.backgroundColor = Colors.white,
  });

  final String data;
  final double size;
  final Color foregroundColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final trimmed = data.trim();
    if (trimmed.isEmpty) {
      return SizedBox(width: size, height: size);
    }

    QrImage? qrImage;
    try {
      final qrCode = QrCode.fromData(
        data: trimmed,
        errorCorrectLevel: QrErrorCorrectLevel.M,
      );
      qrImage = QrImage(qrCode);
    } catch (_) {
      qrImage = null;
    }

    if (qrImage == null) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.qr_code_2_rounded, size: 56),
      );
    }

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: CustomPaint(
        painter: _QrMatrixPainter(
          qrImage: qrImage,
          foregroundColor: foregroundColor,
        ),
      ),
    );
  }
}

class _QrMatrixPainter extends CustomPainter {
  const _QrMatrixPainter({
    required this.qrImage,
    required this.foregroundColor,
  });

  final QrImage qrImage;
  final Color foregroundColor;

  @override
  void paint(Canvas canvas, Size size) {
    final count = qrImage.moduleCount;
    if (count <= 0) return;

    final paint = Paint()
      ..color = foregroundColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;

    final moduleSize = size.width / count;
    // Sedikit overlap 0.2px menghindari garis rambut tipis antar modul pada layar DPI pecahan
    final drawSize = moduleSize + 0.25;

    for (var y = 0; y < count; y++) {
      for (var x = 0; x < count; x++) {
        if (qrImage.isDark(y, x)) {
          canvas.drawRect(
            Rect.fromLTWH(
              x * moduleSize,
              y * moduleSize,
              drawSize,
              drawSize,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrMatrixPainter oldDelegate) {
    return oldDelegate.qrImage != qrImage ||
        oldDelegate.foregroundColor != foregroundColor;
  }
}
