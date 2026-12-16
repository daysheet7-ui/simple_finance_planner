import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../services/receipt_ai_service.dart';
import '../../services/receipt_image_processor.dart';
import '../../services/receipt_ocr_service.dart';
import '../../services/receipt_parser.dart';

/// Hasil yang dikembalikan oleh [ReceiptCameraScreen] ke halaman Scan Struk.
class ReceiptCameraOutcome {
  const ReceiptCameraOutcome({
    required this.receipt,
    this.fallbackNotice,
  });

  final ParsedReceipt receipt;

  /// Pesan singkat jika mode AI Vision sedang offline/gagal dan otomatis memakai hasil Offline.
  final String? fallbackNotice;
}

enum _ScanStage {
  aiming,
  enhancing,
  scanningOcr,
  analyzingAi,
  success,
}

/// Layar Kamera Scan Struk kustom (mirip aplikasi scanner modern):
/// - Bingkai kotak tengah sudut putih untuk memandu posisi struk
/// - Tombol Flash (Torch), Tap-to-Focus, tombol Galeri, & switch cepat Offline / AI Vision
/// - Auto-Crop sesuai bingkai + Contrast Boost (di Isolate terpisah)
/// - Animasi laser & highlight warna pastel di atas baris teks struk + centang hijau saat selesai
class ReceiptCameraScreen extends StatefulWidget {
  const ReceiptCameraScreen({
    super.key,
    required this.initialEngine,
    required this.resolvedApiKey,
    this.initialGalleryImagePath,
    this.onEngineChanged,
  });

  final ReceiptScanEngine initialEngine;
  final String resolvedApiKey;

  /// Jika diisi, layar langsung menjalankan animasi pemindaian pada foto galeri ini.
  final String? initialGalleryImagePath;
  final ValueChanged<ReceiptScanEngine>? onEngineChanged;

  @override
  State<ReceiptCameraScreen> createState() => _ReceiptCameraScreenState();
}

class _ReceiptCameraScreenState extends State<ReceiptCameraScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  CameraController? _controller;
  bool _initializingCamera = true;
  String? _cameraError;
  bool _flashOn = false;
  late ReceiptScanEngine _engine;

  _ScanStage _stage = _ScanStage.aiming;
  String? _frozenImagePath;
  List<OcrTextLine> _detectedLines = const [];
  double _detectedImgW = 1;
  double _detectedImgH = 1;

  // Tap-to-focus visual ring
  Offset? _focusRingPos;
  Timer? _focusRingTimer;

  // Animasi sweeping scan beam & highlight fade-in
  late final AnimationController _scanBeamCtrl;
  late final AnimationController _highlightCtrl;

  // Layout terakhir untuk pemetaan auto-crop akurat
  Size _viewportSize = Size.zero;
  Rect _frameRect = Rect.zero;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine = widget.initialEngine;

    _scanBeamCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );
    _highlightCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );

    if (widget.initialGalleryImagePath != null) {
      _initializingCamera = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _processCapturedFile(
            sourcePath: widget.initialGalleryImagePath!,
            cropRect: null,
            isFromGallery: true,
          );
        }
      });
    } else {
      _initCamera();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.initialGalleryImagePath != null) return;
    final ctrl = _controller;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (ctrl != null && ctrl.value.isInitialized) {
        _controller = null;
        _flashOn = false;
        ctrl.dispose();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_stage == _ScanStage.aiming && _controller == null && !_disposed) {
        _initCamera();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _focusRingTimer?.cancel();
    _scanBeamCtrl.dispose();
    _highlightCtrl.dispose();
    final ctrl = _controller;
    _controller = null;
    ctrl?.dispose();
    super.dispose();
  }

  Future<void> _initCamera() async {
    if (_disposed) return;
    setState(() {
      _initializingCamera = true;
      _cameraError = null;
    });

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _initializingCamera = false;
          _cameraError =
              'Kamera tidak ditemukan pada perangkat ini. Kamu tetap bisa memilih foto dari Galeri.';
        });
        return;
      }

      final backCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      // enableAudio: false -> wajib agar Android/iOS TIDAK meminta izin mikrofon!
      final controller = CameraController(
        backCamera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await controller.initialize();
      try {
        await controller.setFocusMode(FocusMode.auto);
        await controller.setFlashMode(FlashMode.off);
      } catch (_) {}

      if (_disposed || !mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _controller = controller;
        _initializingCamera = false;
        _flashOn = false;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      final denied = e.code.toLowerCase().contains('access') ||
          e.code.toLowerCase().contains('permission');
      setState(() {
        _initializingCamera = false;
        _cameraError = denied
            ? 'Izin kamera ditolak. Aktifkan izin kamera di pengaturan HP atau pilih foto dari Galeri.'
            : 'Gagal membuka kamera (${e.code}). Coba lagi atau pilih foto dari Galeri.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializingCamera = false;
        _cameraError = 'Kamera tidak dapat dibuka: $e';
      });
    }
  }

  Future<void> _toggleFlash() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final nextOn = !_flashOn;
    try {
      await ctrl.setFlashMode(nextOn ? FlashMode.torch : FlashMode.off);
      HapticFeedback.selectionClick();
      if (mounted) setState(() => _flashOn = nextOn);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Flash tidak tersedia pada kamera perangkat ini.'),
          ),
        );
      }
    }
  }

  Future<void> _handleTapToFocus(TapUpDetails details) async {
    if (_stage != _ScanStage.aiming) return;
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (_viewportSize.isEmpty) return;

    final local = details.localPosition;
    final nx = (local.dx / _viewportSize.width).clamp(0.0, 1.0);
    final ny = (local.dy / _viewportSize.height).clamp(0.0, 1.0);

    setState(() => _focusRingPos = local);
    _focusRingTimer?.cancel();
    _focusRingTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _focusRingPos = null);
    });

    try {
      await ctrl.setFocusPoint(Offset(nx, ny));
      await ctrl.setExposurePoint(Offset(nx, ny));
    } catch (_) {}
  }

  void _toggleEngine() {
    if (_stage != _ScanStage.aiming) return;
    if (_engine == ReceiptScanEngine.offline) {
      if (widget.resolvedApiKey.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Isi API Key Gemini gratis dulu di halaman Scan Struk / Pengaturan untuk memakai mode AI Vision.',
            ),
          ),
        );
        return;
      }
      setState(() => _engine = ReceiptScanEngine.aiVision);
      widget.onEngineChanged?.call(ReceiptScanEngine.aiVision);
    } else {
      setState(() => _engine = ReceiptScanEngine.offline);
      widget.onEngineChanged?.call(ReceiptScanEngine.offline);
    }
    HapticFeedback.selectionClick();
  }

  /// Menghitung area Auto-Crop ternormalisasi (0..1) pada foto hasil kamera
  /// berdasarkan kesesuaian persis dengan kotak putih di layar (BoxFit.cover).
  ReceiptCropRect? _computeCameraCropRect() {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return null;
    if (_viewportSize.isEmpty || _frameRect.isEmpty) return null;

    final rawRatio = ctrl.value.aspectRatio;
    if (rawRatio <= 0) return null;

    // Di mode potret, lebar/tinggi foto tegak adalah 1 / controller.value.aspectRatio
    final portraitImgAspect = rawRatio >= 1.0 ? (1.0 / rawRatio) : rawRatio;
    final viewW = _viewportSize.width;
    final viewH = _viewportSize.height;
    final viewAspect = viewW / viewH;

    late final double drawnW;
    late final double drawnH;
    late final double offsetX;
    late final double offsetY;

    if (portraitImgAspect > viewAspect) {
      drawnH = viewH;
      drawnW = viewH * portraitImgAspect;
      offsetX = (viewW - drawnW) / 2.0;
      offsetY = 0;
    } else {
      drawnW = viewW;
      drawnH = viewW / portraitImgAspect;
      offsetX = 0;
      offsetY = (viewH - drawnH) / 2.0;
    }

    final normL = ((_frameRect.left - offsetX) / drawnW).clamp(0.0, 0.90);
    final normT = ((_frameRect.top - offsetY) / drawnH).clamp(0.0, 0.90);
    final normW = (_frameRect.width / drawnW).clamp(0.10, 1.0 - normL);
    final normH = (_frameRect.height / drawnH).clamp(0.10, 1.0 - normT);

    return ReceiptCropRect(
      left: normL,
      top: normT,
      width: normW,
      height: normH,
    );
  }

  Future<void> _capturePhoto() async {
    if (_stage != _ScanStage.aiming) return;
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || ctrl.value.isTakingPicture) {
      return;
    }

    HapticFeedback.mediumImpact();
    final cropRect = _computeCameraCropRect();

    try {
      final shot = await ctrl.takePicture();
      // Matikan torch langsung agar tidak menyilaukan saat proses scan berjalan
      if (_flashOn) {
        try {
          await ctrl.setFlashMode(FlashMode.off);
        } catch (_) {}
        if (mounted) setState(() => _flashOn = false);
      }

      await _processCapturedFile(
        sourcePath: shot.path,
        cropRect: cropRect,
        isFromGallery: false,
        deleteSourceAfter: true,
      );
    } catch (e) {
      if (!mounted) return;
      _resetToAiming('Gagal mengambil foto struk: $e');
    }
  }

  Future<void> _pickFromGallery() async {
    if (_stage != _ScanStage.aiming) return;
    HapticFeedback.selectionClick();
    final path = await ReceiptOcrService.pickGalleryImagePath();
    if (path == null || !mounted) return;

    await _processCapturedFile(
      sourcePath: path,
      cropRect: null,
      isFromGallery: true,
      deleteSourceAfter: false,
    );
  }

  Future<void> _processCapturedFile({
    required String sourcePath,
    required ReceiptCropRect? cropRect,
    required bool isFromGallery,
    bool deleteSourceAfter = false,
  }) async {
    if (!mounted) return;
    setState(() {
      _stage = _ScanStage.enhancing;
      _frozenImagePath = sourcePath;
      _detectedLines = const [];
    });
    _scanBeamCtrl.repeat(reverse: true);
    _highlightCtrl.reset();

    ProcessedReceiptImages? processed;
    try {
      // 1. Auto-Crop & Contrast Boost di Isolate terpisah (anti-lag!)
      processed = await ReceiptImageProcessor.processReceiptFile(
        sourcePath: sourcePath,
        cropRect: cropRect,
        isFromGallery: isFromGallery,
      );
      if (!mounted) return;

      // Ganti gambar beku dengan versi hasil auto-crop yang rapi di dalam bingkai
      setState(() {
        _frozenImagePath = processed!.croppedColorPath;
        _stage = _ScanStage.scanningOcr;
      });

      // 2. Google ML Kit Latin OCR (selalu jalan 100% lokal utk animasi highlight + fallback offline)
      final ocrResult = await ReceiptOcrService.scanProcessedImage(processed);
      if (!mounted) return;

      setState(() {
        _detectedLines = ocrResult.ocrLines;
        _detectedImgW = math.max(1.0, ocrResult.imageWidth);
        _detectedImgH = math.max(1.0, ocrResult.imageHeight);
      });
      if (ocrResult.ocrLines.isNotEmpty) {
        _highlightCtrl.forward();
      }

      var finalReceipt = ocrResult.receipt;
      String? fallbackNotice;

      // 3. Jika user memilih mode AI Vision & API Key tersedia, tingkatkan akurasi lewat Gemini Flash
      final useAi = _engine == ReceiptScanEngine.aiVision &&
          widget.resolvedApiKey.trim().isNotEmpty;

      if (useAi) {
        setState(() => _stage = _ScanStage.analyzingAi);
        try {
          final colorBytes =
              await ReceiptImageProcessor.readBytes(processed.croppedColorPath);
          final aiReceipt = await ReceiptAiService.analyzeReceiptImage(
            imageBytes: colorBytes,
            apiKey: widget.resolvedApiKey,
            ocrHintText: ocrResult.receipt.rawText,
            fallbackDate: ocrResult.receipt.date,
          );
          finalReceipt = aiReceipt;
        } on ReceiptAiException catch (e) {
          fallbackNotice = e.message;
        } catch (_) {
          fallbackNotice =
              'AI Vision sedang tidak terjangkau. Menampilkan hasil pembacaan Offline.';
        }
      } else {
        // Beri jeda singkat (~380ms) agar animasi highlight teks sempat terlihat halus oleh user
        await Future<void>.delayed(const Duration(milliseconds: 380));
      }

      if (!mounted) return;

      // 4. Tampilkan centang hijau sukses singkat seperti video referensi
      _scanBeamCtrl.stop();
      setState(() => _stage = _ScanStage.success);
      HapticFeedback.lightImpact();

      await Future<void>.delayed(const Duration(milliseconds: 460));
      if (!mounted) return;

      Navigator.of(context).pop(
        ReceiptCameraOutcome(
          receipt: finalReceipt,
          fallbackNotice: fallbackNotice,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      if (widget.initialGalleryImagePath != null) {
        Navigator.of(context).pop();
      } else {
        _resetToAiming('Gagal memindai struk: $e');
      }
    } finally {
      await ReceiptImageProcessor.cleanup(
        processed,
        extraSourcePath: deleteSourceAfter ? sourcePath : null,
      );
    }
  }

  void _resetToAiming(String errorMessage) {
    _scanBeamCtrl.stop();
    _highlightCtrl.reset();
    setState(() {
      _stage = _ScanStage.aiming;
      _frozenImagePath = null;
      _detectedLines = const [];
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(errorMessage)),
    );
  }

  Rect _calculateFrameRect(Size viewport) {
    final frameW = math.min(viewport.width * 0.82, 420.0);
    final frameH = math.min(viewport.height * 0.58, 560.0);
    final left = (viewport.width - frameW) / 2.0;
    // Sedikit ke atas dari tengah absolut agar proporsional dengan bar kontrol bawah
    final top = ((viewport.height - frameH) / 2.0 - 18.0)
        .clamp(78.0, math.max(78.0, viewport.height - frameH - 130.0))
        .toDouble();
    return Rect.fromLTWH(left, top, frameW, frameH);
  }

  String _stageStatusLabel() {
    switch (_stage) {
      case _ScanStage.aiming:
        return 'Posisikan struk di dalam bingkai';
      case _ScanStage.enhancing:
        return 'Merapikan & menajamkan struk...';
      case _ScanStage.scanningOcr:
        return 'Memindai struk...';
      case _ScanStage.analyzingAi:
        return 'Membaca detail dengan AI...';
      case _ScanStage.success:
        return 'Struk berhasil dibaca!';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isProcessing = _stage != _ScanStage.aiming;
    final aiActive = _engine == ReceiptScanEngine.aiVision &&
        widget.resolvedApiKey.trim().isNotEmpty;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF090C12),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final viewport = Size(constraints.maxWidth, constraints.maxHeight);
            _viewportSize = viewport;
            final frameRect = _calculateFrameRect(viewport);
            _frameRect = frameRect;

            return Stack(
              fit: StackFit.expand,
              children: [
                // 1. Live Camera Preview (saat membidik)
                if (!isProcessing) _buildCameraLayer(),

                // 2. Dark Cutout Overlay + White Corner Frame (saat membidik)
                if (!isProcessing && _cameraError == null)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _ViewfinderOverlayPainter(
                        frameRect: frameRect,
                        cornerColor: Colors.white,
                      ),
                    ),
                  ),

                // 3. Tap-to-focus gesture & focus ring
                if (!isProcessing && _cameraError == null)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTapUp: _handleTapToFocus,
                    ),
                  ),
                if (_focusRingPos != null && !isProcessing)
                  Positioned(
                    left: _focusRingPos!.dx - 30,
                    top: _focusRingPos!.dy - 30,
                    child: IgnorePointer(
                      child: Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.amberAccent,
                            width: 1.8,
                          ),
                        ),
                      ),
                    ),
                  ),

                // 4. Frozen Cropped Photo + Scan Beam + Pastel OCR Highlights + Checkmark
                if (isProcessing) _buildProcessingOverlay(frameRect),

                // 5. Status Guide Pill tepat di bawah bingkai (saat membidik)
                if (!isProcessing && _cameraError == null)
                  Positioned(
                    left: 24,
                    right: 24,
                    top: frameRect.bottom + 14,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.58),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Text(
                          _stageStatusLabel(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),

                // 6. Top App Bar (Back, Title + Mode Pill, Flash)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                      child: Row(
                        children: [
                          _CircleGlassButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: 'Kembali',
                            onTap: () => Navigator.of(context).pop(),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Foto Struk',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: aiActive
                                        ? AppColors.primary.withValues(alpha: 0.85)
                                        : Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        aiActive
                                            ? Icons.auto_awesome_rounded
                                            : Icons.offline_bolt_rounded,
                                        color: Colors.white,
                                        size: 11.5,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        aiActive
                                            ? 'AI Vision (Gemini)'
                                            : 'Bawaan (Offline Pro)',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (!isProcessing && _cameraError == null)
                            _CircleGlassButton(
                              icon: _flashOn
                                  ? Icons.flash_on_rounded
                                  : Icons.flash_off_rounded,
                              tooltip: _flashOn ? 'Matikan Flash' : 'Nyalakan Flash',
                              highlighted: _flashOn,
                              onTap: _toggleFlash,
                            )
                          else
                            const SizedBox(width: 42),
                        ],
                      ),
                    ),
                  ),
                ),

                // 7. Bottom Controls Bar (Galeri | Shutter | Toggle Mode)
                if (!isProcessing && _cameraError == null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(26, 12, 26, 22),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Galeri
                            _BottomActionButton(
                              icon: Icons.photo_library_rounded,
                              label: 'Galeri',
                              onTap: _pickFromGallery,
                            ),

                            // Shutter Button
                            GestureDetector(
                              onTap: _capturePhoto,
                              child: Container(
                                width: 76,
                                height: 76,
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 3.5,
                                  ),
                                ),
                                child: Container(
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.document_scanner_rounded,
                                    color: AppColors.primary,
                                    size: 28,
                                  ),
                                ),
                              ),
                            ),

                            // Mode Switch (Offline ↔ AI)
                            _BottomActionButton(
                              icon: aiActive
                                  ? Icons.auto_awesome_rounded
                                  : Icons.offline_bolt_rounded,
                              label: aiActive ? 'AI Mode' : 'Offline',
                              highlighted: aiActive,
                              onTap: _toggleEngine,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildCameraLayer() {
    if (_cameraError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.no_photography_rounded,
                  color: Colors.white70,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _cameraError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    onPressed: _initCamera,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Coba Lagi'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _pickFromGallery,
                    icon: const Icon(Icons.photo_library_rounded, size: 18),
                    label: const Text('Pilih Galeri'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final ctrl = _controller;
    if (_initializingCamera || ctrl == null || !ctrl.value.isInitialized) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 12),
            Text(
              'Menyiapkan kamera...',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ),
      );
    }

    final rawRatio = ctrl.value.aspectRatio;
    final portraitRatio = rawRatio >= 1.0 ? (1.0 / rawRatio) : rawRatio;

    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: 1000,
          height: 1000 / portraitRatio,
          child: CameraPreview(ctrl),
        ),
      ),
    );
  }

  Widget _buildProcessingOverlay(Rect frameRect) {
    final isAiStage = _stage == _ScanStage.analyzingAi;
    final isSuccess = _stage == _ScanStage.success;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Latar gelap bersih
        Container(color: const Color(0xFF0A0E17)),

        // Kartu Struk Beku di tengah dengan animasi laser + highlight baris OCR
        Positioned.fromRect(
          rect: frameRect,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_frozenImagePath != null)
                  Image.file(
                    File(_frozenImagePath!),
                    fit: BoxFit.contain,
                  ),

                // Pastel bounding-box highlights di atas tiap baris teks yang terdeteksi ML Kit
                if (_detectedLines.isNotEmpty)
                  AnimatedBuilder(
                    animation: _highlightCtrl,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: _OcrHighlightPainter(
                          lines: _detectedLines,
                          imageWidth: _detectedImgW,
                          imageHeight: _detectedImgH,
                          revealProgress: _highlightCtrl.value,
                        ),
                      );
                    },
                  ),

                // Sweeping laser beam saat memindai
                if (!isSuccess)
                  AnimatedBuilder(
                    animation: _scanBeamCtrl,
                    builder: (context, _) {
                      final y = frameRect.height * _scanBeamCtrl.value;
                      return Positioned(
                        left: 0,
                        right: 0,
                        top: (y - 24).clamp(0.0, math.max(0.0, frameRect.height - 48)),
                        height: 48,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                (isAiStage
                                        ? const Color(0xFF8B5CF6)
                                        : AppColors.cyan)
                                    .withValues(alpha: 0.42),
                                Colors.transparent,
                              ],
                            ),
                          ),
                          child: Center(
                            child: Container(
                              height: 2.2,
                              color: isAiStage
                                  ? const Color(0xFFC4B5FD)
                                  : const Color(0xFF67E8F9),
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                // Overlay redup + centang hijau saat sukses
                if (isSuccess)
                  Container(
                    color: Colors.black.withValues(alpha: 0.34),
                    child: Center(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0.5, end: 1.0),
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutBack,
                        builder: (context, scale, child) =>
                            Transform.scale(scale: scale, child: child),
                        child: Container(
                          width: 78,
                          height: 78,
                          decoration: const BoxDecoration(
                            color: AppColors.income,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 46,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),

        // Bingkai sudut putih elegan mengelilingi foto yang sedang dipindai
        IgnorePointer(
          child: CustomPaint(
            painter: _CornerBracketsOnlyPainter(
              frameRect: frameRect,
              color: isSuccess
                  ? AppColors.income
                  : (isAiStage ? const Color(0xFFA78BFA) : Colors.white),
            ),
          ),
        ),

        // Status pill dengan spinner di bawah kotak
        Positioned(
          left: 24,
          right: 24,
          top: frameRect.bottom + 24,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isSuccess)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.income,
                      size: 18,
                    )
                  else
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: isAiStage
                            ? const Color(0xFFC4B5FD)
                            : const Color(0xFF67E8F9),
                      ),
                    ),
                  const SizedBox(width: 10),
                  Text(
                    _stageStatusLabel(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CircleGlassButton extends StatelessWidget {
  const _CircleGlassButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: highlighted
            ? Colors.amber.withValues(alpha: 0.28)
            : Colors.black.withValues(alpha: 0.45),
        shape: CircleBorder(
          side: BorderSide(
            color: highlighted
                ? Colors.amberAccent
                : Colors.white.withValues(alpha: 0.22),
          ),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(
              icon,
              color: highlighted ? Colors.amberAccent : Colors.white,
              size: 21,
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomActionButton extends StatelessWidget {
  const _BottomActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: highlighted
                    ? AppColors.primary.withValues(alpha: 0.85)
                    : Colors.white.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(
                  color: highlighted
                      ? const Color(0xFFC4B5FD)
                      : Colors.white.withValues(alpha: 0.22),
                ),
              ),
              child: Icon(icon, color: Colors.white, size: 22),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Menggambar lapisan gelap dengan lubang kotak tengah + sudut siku putih bergaya scanner modern.
class _ViewfinderOverlayPainter extends CustomPainter {
  const _ViewfinderOverlayPainter({
    required this.frameRect,
    required this.cornerColor,
  });

  final Rect frameRect;
  final Color cornerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cutoutPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(frameRect, const Radius.circular(20)));

    canvas.drawPath(
      cutoutPath,
      Paint()..color = Colors.black.withValues(alpha: 0.54),
    );

    // Garis panduan tipis di sekeliling bingkai
    canvas.drawRRect(
      RRect.fromRectAndRadius(frameRect, const Radius.circular(20)),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    _drawCornerBrackets(canvas, frameRect, cornerColor);
  }

  @override
  bool shouldRepaint(covariant _ViewfinderOverlayPainter oldDelegate) =>
      oldDelegate.frameRect != frameRect ||
      oldDelegate.cornerColor != cornerColor;
}

class _CornerBracketsOnlyPainter extends CustomPainter {
  const _CornerBracketsOnlyPainter({
    required this.frameRect,
    required this.color,
  });

  final Rect frameRect;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    _drawCornerBrackets(canvas, frameRect, color);
  }

  @override
  bool shouldRepaint(covariant _CornerBracketsOnlyPainter oldDelegate) =>
      oldDelegate.frameRect != frameRect || oldDelegate.color != color;
}

void _drawCornerBrackets(Canvas canvas, Rect rect, Color color) {
  const len = 30.0;
  const r = 18.0;
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.8
    ..strokeCap = StrokeCap.round;

  // Kiri Atas
  canvas.drawPath(
    Path()
      ..moveTo(rect.left, rect.top + len)
      ..lineTo(rect.left, rect.top + r)
      ..quadraticBezierTo(rect.left, rect.top, rect.left + r, rect.top)
      ..lineTo(rect.left + len, rect.top),
    paint,
  );

  // Kanan Atas
  canvas.drawPath(
    Path()
      ..moveTo(rect.right - len, rect.top)
      ..lineTo(rect.right - r, rect.top)
      ..quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + r)
      ..lineTo(rect.right, rect.top + len),
    paint,
  );

  // Kiri Bawah
  canvas.drawPath(
    Path()
      ..moveTo(rect.left, rect.bottom - len)
      ..lineTo(rect.left, rect.bottom - r)
      ..quadraticBezierTo(rect.left, rect.bottom, rect.left + r, rect.bottom)
      ..lineTo(rect.left + len, rect.bottom),
    paint,
  );

  // Kanan Bawah
  canvas.drawPath(
    Path()
      ..moveTo(rect.right - len, rect.bottom)
      ..lineTo(rect.right - r, rect.bottom)
      ..quadraticBezierTo(rect.right, rect.bottom, rect.right, rect.bottom - r)
      ..lineTo(rect.right, rect.bottom - len),
    paint,
  );
}

/// Menggambar blok highlight pastel lembut tepat di atas setiap baris teks yang terbaca ML Kit.
class _OcrHighlightPainter extends CustomPainter {
  const _OcrHighlightPainter({
    required this.lines,
    required this.imageWidth,
    required this.imageHeight,
    required this.revealProgress,
  });

  final List<OcrTextLine> lines;
  final double imageWidth;
  final double imageHeight;
  final double revealProgress;

  static const _pastelPalette = [
    Color(0xFF38BDF8), // Sky cyan
    Color(0xFFF472B6), // Soft pink
    Color(0xFFA78BFA), // Soft violet
    Color(0xFF34D399), // Soft emerald
    Color(0xFFFBBF24), // Warm amber
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (lines.isEmpty || imageWidth <= 0 || imageHeight <= 0) return;

    // Hitung ukuran & offset gambar BoxFit.contain di dalam kotak bingkai
    final imgAspect = imageWidth / imageHeight;
    final boxAspect = size.width / size.height;

    late final double drawnW;
    late final double drawnH;
    late final double offsetX;
    late final double offsetY;

    if (imgAspect > boxAspect) {
      drawnW = size.width;
      drawnH = size.width / imgAspect;
      offsetX = 0;
      offsetY = (size.height - drawnH) / 2.0;
    } else {
      drawnH = size.height;
      drawnW = size.height * imgAspect;
      offsetX = (size.width - drawnW) / 2.0;
      offsetY = 0;
    }

    final visibleCount = (lines.length * revealProgress).ceil().clamp(0, lines.length);
    for (var i = 0; i < visibleCount; i++) {
      final line = lines[i];
      final l = offsetX + (line.left / imageWidth) * drawnW;
      final t = offsetY + (line.top / imageHeight) * drawnH;
      final r = offsetX + (line.right / imageWidth) * drawnW;
      final b = offsetY + (line.bottom / imageHeight) * drawnH;
      if (r <= l || b <= t) continue;

      final rect = Rect.fromLTRB(l - 2, t - 1, r + 2, b + 1);
      final color = _pastelPalette[i % _pastelPalette.length];

      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()..color = color.withValues(alpha: 0.32),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()
          ..color = color.withValues(alpha: 0.72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OcrHighlightPainter oldDelegate) =>
      oldDelegate.lines != lines ||
      oldDelegate.revealProgress != revealProgress;
}
