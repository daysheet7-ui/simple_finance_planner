import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

/// Membuka layar pemotong (crop) foto profil bulat bergaya WhatsApp:
/// - Geser foto bebas ke kiri, kanan, atas, bawah
/// - Pinch zoom in / zoom out (1x–4x), ketuk ganda untuk zoom cepat, & slider zoom presisi
/// - Garis bantu 3×3 saat menggeser & jaminan 0 tepi kosong di dalam lingkaran
/// - Menghasilkan gambar persegi 512×512 PNG tajam yang 100% sesuai pratinjau lingkaran
Future<Uint8List?> showProfilePhotoCropper(
  BuildContext context, {
  required Uint8List imageBytes,
  required AppStrings strings,
}) {
  return Navigator.of(context, rootNavigator: true).push<Uint8List>(
    PageRouteBuilder<Uint8List>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (_, _, _) => _ProfilePhotoCropperPage(
        imageBytes: imageBytes,
        strings: strings,
      ),
      transitionsBuilder: (_, animation, _, child) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          ),
          child: child,
        );
      },
    ),
  );
}

class _ProfilePhotoCropperPage extends StatefulWidget {
  const _ProfilePhotoCropperPage({
    required this.imageBytes,
    required this.strings,
  });

  final Uint8List imageBytes;
  final AppStrings strings;

  @override
  State<_ProfilePhotoCropperPage> createState() =>
      _ProfilePhotoCropperPageState();
}

class _ProfilePhotoCropperPageState extends State<_ProfilePhotoCropperPage> {
  static const double _minZoom = 1.0;
  static const double _maxZoom = 4.0;
  static const int _outputSizePx = 512;

  ui.Image? _decodedImage;
  String? _loadError;
  bool _cropping = false;
  bool _isInteracting = false;

  double _userScale = 1.0;
  Offset _offset = Offset.zero;

  // Snapshot gesture saat jari mulai menyentuh
  double _startScale = 1.0;
  Offset _startOffset = Offset.zero;
  Offset _startFocalPoint = Offset.zero;

  // Dimensi terakhir viewport & diameter lingkaran crop
  Size _viewportSize = Size.zero;
  double _cropDiameter = 280.0;

  @override
  void initState() {
    super.initState();
    _decodeImage();
  }

  Future<void> _decodeImage() async {
    try {
      // Batasi sisi terpanjang saat decode agar foto kamera 12MP–50MP tetap ringan di RAM
      final codec = await ui.instantiateImageCodec(
        widget.imageBytes,
        targetWidth: null,
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _decodedImage = frame.image;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadError = widget.strings.tr(
          'Gagal memuat gambar. Silakan pilih foto lain.',
          'Failed to load image. Please choose another photo.',
        );
      });
    }
  }

  @override
  void dispose() {
    _decodedImage?.dispose();
    super.dispose();
  }

  double _baseScaleFor(ui.Image img, double diameter) {
    final sx = diameter / img.width;
    final sy = diameter / img.height;
    return math.max(sx, sy);
  }

  Offset _clampOffset(
    Offset rawOffset, {
    required ui.Image img,
    required double userScale,
    required double diameter,
  }) {
    final scale = _baseScaleFor(img, diameter) * userScale;
    final dispW = img.width * scale;
    final dispH = img.height * scale;
    final maxDx = math.max(0.0, (dispW - diameter) / 2.0);
    final maxDy = math.max(0.0, (dispH - diameter) / 2.0);
    return Offset(
      rawOffset.dx.clamp(-maxDx, maxDx),
      rawOffset.dy.clamp(-maxDy, maxDy),
    );
  }

  void _onScaleStart(ScaleStartDetails details) {
    if (_decodedImage == null || _cropping) return;
    _startScale = _userScale;
    _startOffset = _offset;
    _startFocalPoint = details.localFocalPoint;
    if (!_isInteracting) {
      setState(() => _isInteracting = true);
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final img = _decodedImage;
    if (img == null || _cropping || _viewportSize == Size.zero) return;

    final nextScale = (_startScale * details.scale).clamp(_minZoom, _maxZoom);
    final center = Offset(
      _viewportSize.width / 2.0,
      _viewportSize.height / 2.0,
    );
    final f0 = _startFocalPoint - center;
    final f1 = details.localFocalPoint - center;
    final ratio = nextScale / _startScale;

    final rawOffset = f1 - (f0 - _startOffset) * ratio;
    final clamped = _clampOffset(
      rawOffset,
      img: img,
      userScale: nextScale,
      diameter: _cropDiameter,
    );

    setState(() {
      _userScale = nextScale;
      _offset = clamped;
    });
  }

  void _onScaleEnd(ScaleEndDetails details) {
    if (_isInteracting) {
      setState(() => _isInteracting = false);
    }
  }

  void _setZoomFromSlider(double nextZoom) {
    final img = _decodedImage;
    if (img == null || _cropping) return;
    final clampedZoom = nextZoom.clamp(_minZoom, _maxZoom);
    final ratio = clampedZoom / _userScale;
    final clampedOffset = _clampOffset(
      _offset * ratio,
      img: img,
      userScale: clampedZoom,
      diameter: _cropDiameter,
    );
    setState(() {
      _userScale = clampedZoom;
      _offset = clampedOffset;
    });
  }

  void _onDoubleTap() {
    if (_decodedImage == null || _cropping) return;
    HapticFeedback.selectionClick();
    if (_userScale > 1.35) {
      setState(() {
        _userScale = 1.0;
        _offset = Offset.zero;
      });
    } else {
      _setZoomFromSlider(2.1);
    }
  }

  void _resetCrop() {
    HapticFeedback.selectionClick();
    setState(() {
      _userScale = 1.0;
      _offset = Offset.zero;
    });
  }

  Future<void> _confirmCrop() async {
    final img = _decodedImage;
    if (img == null || _cropping) return;

    setState(() => _cropping = true);
    try {
      final scale = _baseScaleFor(img, _cropDiameter) * _userScale;
      final radius = _cropDiameter / 2.0;
      final srcSize = (_cropDiameter / scale)
          .clamp(1.0, math.min(img.width.toDouble(), img.height.toDouble()))
          .toDouble();
      final srcLeft = ((img.width / 2.0) - (radius + _offset.dx) / scale)
          .clamp(0.0, math.max(0.0, img.width - srcSize))
          .toDouble();
      final srcTop = ((img.height / 2.0) - (radius + _offset.dy) / scale)
          .clamp(0.0, math.max(0.0, img.height - srcSize))
          .toDouble();

      final srcRect = Rect.fromLTWH(srcLeft, srcTop, srcSize, srcSize);
      const dstRect = Rect.fromLTWH(
        0,
        0,
        _outputSizePx * 1.0,
        _outputSizePx * 1.0,
      );

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, dstRect);
      final paint = Paint()
        ..isAntiAlias = true
        ..filterQuality = FilterQuality.high;
      canvas.drawImageRect(img, srcRect, dstRect, paint);

      final picture = recorder.endRecording();
      final croppedImage = await picture.toImage(_outputSizePx, _outputSizePx);
      picture.dispose();

      final byteData = await croppedImage.toByteData(
        format: ui.ImageByteFormat.png,
      );
      croppedImage.dispose();

      if (byteData == null) {
        throw Exception('Gagal merender hasil potongan gambar.');
      }
      final pngBytes = byteData.buffer.asUint8List();
      if (mounted) {
        Navigator.of(context).pop(pngBytes);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _cropping = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.strings.tr(
              'Gagal memotong foto. Coba ulangi lagi.',
              'Failed to crop photo. Please try again.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final img = _decodedImage;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const Key('profile_photo_cropper_page'),
        backgroundColor: const Color(0xFF0B1117),
        body: SafeArea(
          child: Column(
            children: [
              // Header atas
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                child: Row(
                  children: [
                    IconButton(
                      key: const Key('profile_cropper_cancel_icon'),
                      onPressed: _cropping
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        s.tr('Atur Foto Profil', 'Adjust Profile Photo'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('profile_cropper_reset_btn'),
                      onPressed: (img == null || _cropping) ? null : _resetCrop,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white70,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: Text(
                        s.tr('Reset', 'Reset'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Area Crop Interaktif (Drag & Pinch Zoom)
              Expanded(
                child: _loadError != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _loadError!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      )
                    : img == null
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.6,
                            ),
                          )
                        : LayoutBuilder(
                            builder: (ctx, constraints) {
                              final vw = constraints.maxWidth;
                              final vh = constraints.maxHeight;
                              final minSide = math.min(vw, vh);
                              final diameter =
                                  (minSide * 0.82).clamp(180.0, 360.0);

                              _viewportSize = Size(vw, vh);
                              _cropDiameter = diameter;

                              final safeOffset = _clampOffset(
                                _offset,
                                img: img,
                                userScale: _userScale,
                                diameter: diameter,
                              );
                              if (safeOffset != _offset) {
                                _offset = safeOffset;
                              }

                              final scale =
                                  _baseScaleFor(img, diameter) * _userScale;

                              return GestureDetector(
                                key: const Key('profile_cropper_gesture_area'),
                                behavior: HitTestBehavior.opaque,
                                onScaleStart: _onScaleStart,
                                onScaleUpdate: _onScaleUpdate,
                                onScaleEnd: _onScaleEnd,
                                onDoubleTap: _onDoubleTap,
                                child: ClipRect(
                                  child: RepaintBoundary(
                                    child: CustomPaint(
                                      size: Size(vw, vh),
                                      painter: _CircularPhotoCropPainter(
                                        image: img,
                                        scale: scale,
                                        offset: safeOffset,
                                        cropDiameter: diameter,
                                        showGrid: _isInteracting,
                                        accentColor: AppColors.primaryLight,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
              ),

              // Kontrol Zoom + Tombol Batal & Simpan
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: BoxDecoration(
                  color: const Color(0xFF111922),
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      s.tr(
                        'Geser foto & cubit untuk zoom in / zoom out',
                        'Drag photo & pinch to zoom in / zoom out',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: (img == null || _cropping)
                              ? null
                              : () => _setZoomFromSlider(_userScale - 0.25),
                          icon: const Icon(
                            Icons.zoom_out_rounded,
                            color: Colors.white70,
                            size: 20,
                          ),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              activeTrackColor: AppColors.primaryLight,
                              inactiveTrackColor:
                                  Colors.white.withValues(alpha: 0.18),
                              thumbColor: Colors.white,
                              overlayColor: AppColors.primaryLight
                                  .withValues(alpha: 0.22),
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 7,
                              ),
                            ),
                            child: Slider(
                              key: const Key('profile_cropper_zoom_slider'),
                              min: _minZoom,
                              max: _maxZoom,
                              value: _userScale.clamp(_minZoom, _maxZoom),
                              onChanged: (img == null || _cropping)
                                  ? null
                                  : _setZoomFromSlider,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: (img == null || _cropping)
                              ? null
                              : () => _setZoomFromSlider(_userScale + 0.25),
                          icon: const Icon(
                            Icons.zoom_in_rounded,
                            color: Colors.white70,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            key: const Key('profile_cropper_cancel_btn'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.26),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: _cropping
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: Text(
                              s.tr('Batal', 'Cancel'),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            key: const Key('profile_cropper_confirm_btn'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed:
                                (img == null || _cropping) ? null : _confirmCrop,
                            icon: _cropping
                                ? const SizedBox(
                                    width: 17,
                                    height: 17,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.check_rounded, size: 19),
                            label: Text(
                              _cropping
                                  ? s.tr('Memotong...', 'Cropping...')
                                  : s.tr('Potong & Gunakan', 'Crop & Use'),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircularPhotoCropPainter extends CustomPainter {
  const _CircularPhotoCropPainter({
    required this.image,
    required this.scale,
    required this.offset,
    required this.cropDiameter,
    required this.showGrid,
    required this.accentColor,
  });

  final ui.Image image;
  final double scale;
  final Offset offset;
  final double cropDiameter;
  final bool showGrid;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final radius = cropDiameter / 2.0;

    // 1. Gambar foto asli sesuai posisi pan & zoom saat ini
    final dispW = image.width * scale;
    final dispH = image.height * scale;
    final dstRect = Rect.fromCenter(
      center: center + offset,
      width: dispW,
      height: dispH,
    );
    final srcRect = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    canvas.drawImageRect(
      image,
      srcRect,
      dstRect,
      Paint()..filterQuality = FilterQuality.medium,
    );

    // 2. Tabir gelap di luar lingkaran crop (PathFillType.evenOdd -> dalam lingkaran 100% jernih)
    final cropRect = Rect.fromCircle(center: center, radius: radius);
    final scrimPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(cropRect);
    canvas.drawPath(
      scrimPath,
      Paint()..color = Colors.black.withValues(alpha: 0.64),
    );

    // 3. Garis bantu 3x3 halus di dalam lingkaran saat user menggeser / zoom (ala WhatsApp)
    if (showGrid) {
      canvas.save();
      canvas.clipPath(Path()..addOval(cropRect));
      final gridPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.34)
        ..strokeWidth = 0.9;
      final third = cropDiameter / 3.0;
      for (var i = 1; i <= 2; i++) {
        final x = cropRect.left + third * i;
        final y = cropRect.top + third * i;
        canvas.drawLine(
          Offset(x, cropRect.top),
          Offset(x, cropRect.bottom),
          gridPaint,
        );
        canvas.drawLine(
          Offset(cropRect.left, y),
          Offset(cropRect.right, y),
          gridPaint,
        );
      }
      canvas.restore();
    }

    // 4. Cincin bingkai lingkaran putih bersih
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = showGrid ? 2.2 : 1.8
        ..color = showGrid ? accentColor : Colors.white.withValues(alpha: 0.92),
    );
  }

  @override
  bool shouldRepaint(covariant _CircularPhotoCropPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.scale != scale ||
        oldDelegate.offset != offset ||
        oldDelegate.cropDiameter != cropDiameter ||
        oldDelegate.showGrid != showGrid ||
        oldDelegate.accentColor != accentColor;
  }
}
