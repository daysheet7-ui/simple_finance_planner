import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../providers/app_providers.dart';
import '../../services/privacy_shield_guard.dart';
import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import 'card_image_helper.dart' as img_helper;
import 'keyboard_inset_padding.dart';
import 'pro_upgrade_sheet.dart';
import 'profile_photo_cropper_dialog.dart';
import 'unsaved_changes_guard.dart';

/// 3 Pilihan Cepat Avatar bergaya ilustrasi modern (acuan Livin' by Mandiri)
class LivinAvatarPreset {
  const LivinAvatarPreset({
    required this.id,
    required this.label,
  });

  final String id;
  final String label;

  static const String prefix = 'preset:';

  static const List<LivinAvatarPreset> presets = [
    LivinAvatarPreset(id: 'preset:livin_pria', label: 'Kasual'),
    LivinAvatarPreset(id: 'preset:livin_wanita', label: 'Elegan'),
    LivinAvatarPreset(id: 'preset:livin_smart', label: 'Smart'),
  ];

  static bool isPreset(String? path) =>
      path != null && path.startsWith(prefix);
}

/// Widget avatar bundar profil pengguna (mendukung 3 preset avatar cepat ala Livin',
/// foto PP custom dari galeri, atau inisial nama).
/// Ringan 120Hz: preset digambar lewat Canvas vektor, foto galeri di-downsample via `cacheWidth`.
class UserAvatarWidget extends StatelessWidget {
  const UserAvatarWidget({
    super.key,
    required this.profile,
    this.size = 44,
    this.borderWidth = 0,
    this.borderColor,
    this.showShadow = false,
  });

  final UserProfile profile;
  final double size;
  final double borderWidth;
  final Color? borderColor;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    final isPreset = LivinAvatarPreset.isPreset(profile.avatarPath);
    final photoWidget = !isPreset
        ? img_helper.buildCustomCardImageWidget(
            profile.avatarPath,
            cacheWidth: (size * 3).round().clamp(96, 240),
          )
        : null;

    final initials = _extractInitials(profile.displayName);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: (!isPreset && photoWidget == null)
            ? AppColors.brandGradient(context)
            : null,
        color: photoWidget != null ? AppColors.primaryDeep : null,
        border: borderWidth > 0
            ? Border.all(
                color: borderColor ?? Colors.white.withValues(alpha: 0.85),
                width: borderWidth,
              )
            : null,
        boxShadow: showShadow ? AppColors.brandGlowShadow(context) : null,
      ),
      child: ClipOval(
        child: isPreset
            ? CustomPaint(
                size: Size.square(size),
                painter: _LivinVectorAvatarPainter(
                  presetId: profile.avatarPath!,
                ),
              )
            : (photoWidget ??
                Center(
                  child: initials.isNotEmpty
                      ? Text(
                          initials,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: (size * 0.37).clamp(9.0, 26.0),
                            letterSpacing: -0.3,
                          ),
                        )
                      : Icon(
                          Icons.person_rounded,
                          color: Colors.white,
                          size: size * 0.54,
                        ),
                )),
      ),
    );
  }

  static String _extractInitials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }
}

/// Painter ilustrasi vektor datar 3 avatar cepat (acuan gaya karakter ceria Livin' by Mandiri)
class _LivinVectorAvatarPainter extends CustomPainter {
  const _LivinVectorAvatarPainter({required this.presetId});

  final String presetId;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;

    switch (presetId) {
      case 'preset:livin_wanita':
        _paintWanita(canvas, rect, w, h);
        break;
      case 'preset:livin_smart':
        _paintSmart(canvas, rect, w, h);
        break;
      case 'preset:livin_pria':
      default:
        _paintPria(canvas, rect, w, h);
        break;
    }
  }

  void _paintPria(Canvas canvas, Rect rect, double w, double h) {
    // Latar biru langit cerah ala Livin'
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
        ).createShader(rect),
    );

    // Bahu / Kemeja biru tua
    final shirt = Path()
      ..moveTo(w * 0.14, h * 1.02)
      ..quadraticBezierTo(w * 0.18, h * 0.72, w * 0.50, h * 0.70)
      ..quadraticBezierTo(w * 0.82, h * 0.72, w * 0.86, h * 1.02)
      ..close();
    canvas.drawPath(shirt, Paint()..color = const Color(0xFF0F294A));

    // Kerah putih + aksen emas Mandiri
    final collar = Path()
      ..moveTo(w * 0.38, h * 0.71)
      ..lineTo(w * 0.50, h * 0.84)
      ..lineTo(w * 0.62, h * 0.71)
      ..close();
    canvas.drawPath(collar, Paint()..color = Colors.white);
    canvas.drawCircle(
      Offset(w * 0.50, h * 0.84),
      w * 0.04,
      Paint()..color = const Color(0xFFF59E0B),
    );

    // Leher
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.43, h * 0.58, w * 0.14, h * 0.16),
        Radius.circular(w * 0.06),
      ),
      Paint()..color = const Color(0xFFF2BE98),
    );

    // Telinga
    final skin = Paint()..color = const Color(0xFFFFCFA8);
    canvas.drawCircle(Offset(w * 0.28, h * 0.45), w * 0.055, skin);
    canvas.drawCircle(Offset(w * 0.72, h * 0.45), w * 0.055, skin);

    // Wajah bulat bersih
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.44),
        width: w * 0.44,
        height: h * 0.46,
      ),
      skin,
    );

    // Rambut modern bergelombang
    final hair = Path()
      ..moveTo(w * 0.27, h * 0.42)
      ..quadraticBezierTo(w * 0.25, h * 0.17, w * 0.51, h * 0.16)
      ..quadraticBezierTo(w * 0.76, h * 0.17, w * 0.73, h * 0.42)
      ..quadraticBezierTo(w * 0.69, h * 0.29, w * 0.57, h * 0.29)
      ..quadraticBezierTo(w * 0.40, h * 0.32, w * 0.27, h * 0.42)
      ..close();
    canvas.drawPath(hair, Paint()..color = const Color(0xFF16243A));

    // Mata & senyum ramah
    _drawFriendlyFace(canvas, w, h);
  }

  void _paintWanita(Canvas canvas, Rect rect, double w, double h) {
    // Latar emerald segar DaySheet
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF34D399), Color(0xFF0D9488)],
        ).createShader(rect),
    );

    // Siluet hijab/kerudung modern rapi (royal navy-teal)
    final hijabOuter = Path()
      ..moveTo(w * 0.15, h * 1.02)
      ..quadraticBezierTo(w * 0.18, h * 0.54, w * 0.26, h * 0.34)
      ..quadraticBezierTo(w * 0.32, h * 0.15, w * 0.50, h * 0.15)
      ..quadraticBezierTo(w * 0.68, h * 0.15, w * 0.74, h * 0.34)
      ..quadraticBezierTo(w * 0.82, h * 0.54, w * 0.85, h * 1.02)
      ..close();
    canvas.drawPath(hijabOuter, Paint()..color = const Color(0xFF0E3A5D));

    // Aksen lipatan kerudung
    final drape = Path()
      ..moveTo(w * 0.24, h * 0.72)
      ..quadraticBezierTo(w * 0.50, h * 0.86, w * 0.76, h * 0.72)
      ..lineTo(w * 0.84, h * 1.02)
      ..lineTo(w * 0.16, h * 1.02)
      ..close();
    canvas.drawPath(drape, Paint()..color = const Color(0xFF145382));

    // Wajah bersih
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.45),
        width: w * 0.40,
        height: h * 0.43,
      ),
      Paint()..color = const Color(0xFFFFD5B2),
    );

    // Poni inner tipis di dahi atas
    final inner = Path()
      ..moveTo(w * 0.31, h * 0.37)
      ..quadraticBezierTo(w * 0.50, h * 0.24, w * 0.69, h * 0.37)
      ..quadraticBezierTo(w * 0.63, h * 0.22, w * 0.50, h * 0.22)
      ..quadraticBezierTo(w * 0.37, h * 0.22, w * 0.31, h * 0.37)
      ..close();
    canvas.drawPath(inner, Paint()..color = const Color(0xFF0A2A45));

    // Pipi merona halus + mata & senyum
    final blush = Paint()..color = const Color(0xFFF472B6).withValues(alpha: 0.28);
    canvas.drawCircle(Offset(w * 0.38, h * 0.50), w * 0.045, blush);
    canvas.drawCircle(Offset(w * 0.62, h * 0.50), w * 0.045, blush);
    _drawFriendlyFace(canvas, w, h);
  }

  void _paintSmart(Canvas canvas, Rect rect, double w, double h) {
    // Latar emas hangat ikonik Livin' Mandiri
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFDE047), Color(0xFFF59E0B)],
        ).createShader(rect),
    );

    // Jaket smart-casual biru cerah
    final jacket = Path()
      ..moveTo(w * 0.14, h * 1.02)
      ..quadraticBezierTo(w * 0.20, h * 0.72, w * 0.50, h * 0.70)
      ..quadraticBezierTo(w * 0.80, h * 0.72, w * 0.86, h * 1.02)
      ..close();
    canvas.drawPath(jacket, Paint()..color = const Color(0xFF0284C7));

    // Kaos dalam putih
    final tee = Path()
      ..moveTo(w * 0.39, h * 0.71)
      ..quadraticBezierTo(w * 0.50, h * 0.85, w * 0.61, h * 0.71)
      ..close();
    canvas.drawPath(tee, Paint()..color = Colors.white);

    // Leher & Wajah
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.43, h * 0.58, w * 0.14, h * 0.16),
        Radius.circular(w * 0.06),
      ),
      Paint()..color = const Color(0xFFEBB68C),
    );
    final skin = Paint()..color = const Color(0xFFFFCCA2);
    canvas.drawCircle(Offset(w * 0.28, h * 0.45), w * 0.052, skin);
    canvas.drawCircle(Offset(w * 0.72, h * 0.45), w * 0.052, skin);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.44),
        width: w * 0.43,
        height: h * 0.45,
      ),
      skin,
    );

    // Rambut rapi belah samping
    final hair = Path()
      ..moveTo(w * 0.27, h * 0.40)
      ..quadraticBezierTo(w * 0.26, h * 0.16, w * 0.50, h * 0.15)
      ..quadraticBezierTo(w * 0.74, h * 0.16, w * 0.73, h * 0.40)
      ..quadraticBezierTo(w * 0.65, h * 0.27, w * 0.46, h * 0.27)
      ..quadraticBezierTo(w * 0.34, h * 0.29, w * 0.27, h * 0.40)
      ..close();
    canvas.drawPath(hair, Paint()..color = const Color(0xFF1E293B));

    // Mata & senyum + kacamata bundar modern
    _drawFriendlyFace(canvas, w, h);

    final glassPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.038).clamp(1.0, 2.6);
    canvas.drawCircle(Offset(w * 0.41, h * 0.44), w * 0.075, glassPaint);
    canvas.drawCircle(Offset(w * 0.59, h * 0.44), w * 0.075, glassPaint);
    canvas.drawLine(
      Offset(w * 0.485, h * 0.44),
      Offset(w * 0.515, h * 0.44),
      glassPaint,
    );
  }

  void _drawFriendlyFace(Canvas canvas, double w, double h) {
    final eyePaint = Paint()..color = const Color(0xFF0F172A);
    final eyeRadius = (w * 0.028).clamp(0.8, 2.4);
    canvas.drawCircle(Offset(w * 0.41, h * 0.44), eyeRadius, eyePaint);
    canvas.drawCircle(Offset(w * 0.59, h * 0.44), eyeRadius, eyePaint);

    final smilePaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.032).clamp(1.0, 2.4)
      ..strokeCap = StrokeCap.round;
    final smile = Path()
      ..moveTo(w * 0.43, h * 0.54)
      ..quadraticBezierTo(w * 0.50, h * 0.60, w * 0.57, h * 0.54);
    canvas.drawPath(smile, smilePaint);
  }

  @override
  bool shouldRepaint(covariant _LivinVectorAvatarPainter oldDelegate) =>
      oldDelegate.presetId != presetId;
}

enum _ProfilePhotoSourceAction { camera, gallery, delete }

bool _supportsNativeCamera() =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

Future<bool> _ensureProForProfilePhoto(
  BuildContext context,
  WidgetRef ref,
) async {
  if (ref.read(isProPlanProvider)) return true;
  final s = ref.read(appStringsProvider);
  await showProUpgradeSheet(
    context,
    ref,
    reason: s.tr(
      'Upload foto profil sendiri dari kamera/galeri khusus pengguna fimo Pro. Pada paket Free, Anda dapat menggunakan 3 pilihan avatar bawaan atau inisial.',
      'Uploading a custom profile photo from camera/gallery is exclusive to fimo Pro. On Free, you can use the 3 built-in avatars or initials.',
    ),
  );
  return false;
}

/// Memilih foto dari Kamera atau Galeri HP (tanpa memicu layar privasi hijau),
/// membuka editor potong bulat ala WhatsApp, lalu menyimpan hasilnya secara lokal.
Future<String?> _pickAndCropProfilePhoto(
  BuildContext context,
  WidgetRef ref, {
  required ImageSource source,
}) async {
  if (!await _ensureProForProfilePhoto(context, ref)) {
    return null;
  }

  final pickedBytes = await PrivacyShieldGuard.runWithoutShield(() async {
    if (_supportsNativeCamera()) {
      final xFile = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 92,
      );
      if (xFile == null) return null;
      return xFile.readAsBytes();
    }
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return null;
    return picked.files.first.bytes;
  });

  if (pickedBytes == null || pickedBytes.isEmpty || !context.mounted) {
    return null;
  }

  final croppedBytes = await showProfilePhotoCropper(
    context,
    imageBytes: pickedBytes,
    strings: ref.read(appStringsProvider),
  );
  if (croppedBytes == null || croppedBytes.isEmpty) {
    return null;
  }

  return img_helper.persistCustomCardImage(
    sourcePath: 'profile_avatar.png',
    bytes: croppedBytes,
  );
}

/// Bottom sheet aksi "Foto profil" ala WhatsApp (Kamera, Galeri, & ikon Hapus di kanan atas).
Future<_ProfilePhotoSourceAction?> _showProfilePhotoSourceSheet(
  BuildContext context, {
  required AppStrings strings,
  required bool isPro,
  required bool hasPhoto,
}) {
  final s = strings;
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final canCamera = _supportsNativeCamera();

  return showModalBottomSheet<_ProfilePhotoSourceAction>(
    context: context,
    useRootNavigator: true,
    backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      return SafeArea(
        top: false,
        child: Padding(
          key: const Key('profile_photo_source_sheet'),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header ala WhatsApp: [X]  Foto profil  [Hapus]
              Row(
                children: [
                  IconButton(
                    key: const Key('profile_source_close_btn'),
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                    icon: const Icon(Icons.close_rounded, size: 22),
                  ),
                  Expanded(
                    child: Text(
                      s.tr('Foto profil', 'Profile photo'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  if (hasPhoto)
                    IconButton(
                      key: const Key('profile_photo_delete_btn'),
                      tooltip: s.tr('Hapus foto profil', 'Remove profile photo'),
                      onPressed: () => Navigator.of(sheetCtx)
                          .pop(_ProfilePhotoSourceAction.delete),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 22,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    )
                  else
                    const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 6),
              if (canCamera)
                ListTile(
                  key: const Key('profile_source_camera_btn'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: Icon(
                    Icons.camera_alt_outlined,
                    color: theme.colorScheme.onSurface,
                  ),
                  title: Row(
                    children: [
                      Text(
                        s.tr('Kamera', 'Camera'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      if (!isPro) ...[
                        const SizedBox(width: 8),
                        const ProLockBadge(compact: true),
                      ],
                    ],
                  ),
                  onTap: () => Navigator.of(sheetCtx)
                      .pop(_ProfilePhotoSourceAction.camera),
                ),
              ListTile(
                key: const Key('profile_source_gallery_btn'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                leading: Icon(
                  Icons.photo_library_outlined,
                  color: theme.colorScheme.onSurface,
                ),
                title: Row(
                  children: [
                    Text(
                      s.tr('Galeri', 'Gallery'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    if (!isPro) ...[
                      const SizedBox(width: 8),
                      const ProLockBadge(compact: true),
                    ],
                  ],
                ),
                onTap: () => Navigator.of(sheetCtx)
                    .pop(_ProfilePhotoSourceAction.gallery),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<bool> _confirmRemoveProfilePhoto(
  BuildContext context,
  AppStrings s,
) async {
  final ok = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (dialogCtx) => AlertDialog(
      title: Text(s.tr('Hapus foto profil?', 'Remove profile photo?')),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(false),
          child: Text(s.tr('Batal', 'Cancel')),
        ),
        TextButton(
          key: const Key('profile_delete_confirm_btn'),
          style: TextButton.styleFrom(foregroundColor: AppColors.expense),
          onPressed: () => Navigator.of(dialogCtx).pop(true),
          child: Text(
            s.tr('Hapus', 'Remove'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Membuka tampilan layar penuh (Full-Screen View) foto profil ala WhatsApp:
/// - Foto tampil besar di latar hitam dengan zoom cubit & ketuk 2x (`InteractiveViewer`)
/// - Bilah atas: tombol kembali (`←`) + judul `Foto profil` + ikon **Pensil (`✎`)** di kanan atas
/// - Mengetuk ikon Pensil membuka menu Kamera, Galeri (dengan crop bulat), & Hapus foto profil
Future<void> showProfilePhotoViewer(
  BuildContext context,
  WidgetRef ref, {
  required UserProfile profile,
  required Future<void> Function(String? nextPath) onAvatarUpdated,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 185),
      reverseTransitionDuration: const Duration(milliseconds: 155),
      pageBuilder: (_, _, _) => _ProfilePhotoViewerPage(
        initialProfile: profile,
        parentRef: ref,
        onAvatarUpdated: onAvatarUpdated,
      ),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInQuad,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class _ProfilePhotoViewerPage extends StatefulWidget {
  const _ProfilePhotoViewerPage({
    required this.initialProfile,
    required this.parentRef,
    required this.onAvatarUpdated,
  });

  final UserProfile initialProfile;
  final WidgetRef parentRef;
  final Future<void> Function(String? nextPath) onAvatarUpdated;

  @override
  State<_ProfilePhotoViewerPage> createState() =>
      _ProfilePhotoViewerPageState();
}

class _ProfilePhotoViewerPageState extends State<_ProfilePhotoViewerPage> {
  final TransformationController _transformCtrl = TransformationController();
  late String? _avatarPath = widget.initialProfile.avatarPath;
  bool _busy = false;

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  void _toggleDoubleTapZoom() {
    final currentScale = _transformCtrl.value.getMaxScaleOnAxis();
    if (currentScale > 1.25) {
      _transformCtrl.value = Matrix4.identity();
    } else {
      final size = MediaQuery.sizeOf(context);
      final cx = size.width / 2;
      final cy = size.height / 2;
      const scale = 2.4;
      _transformCtrl.value = Matrix4.identity()
        ..translateByDouble(cx * (1 - scale), cy * (1 - scale), 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
    }
  }

  Future<void> _onEditTap() async {
    if (_busy) return;
    final ref = widget.parentRef;
    final s = ref.read(appStringsProvider);
    final isPro = ref.read(isProPlanProvider);
    final hasPhoto = _avatarPath != null && _avatarPath!.isNotEmpty;

    final action = await _showProfilePhotoSourceSheet(
      context,
      strings: s,
      isPro: isPro,
      hasPhoto: hasPhoto,
    );
    if (action == null || !mounted) return;

    if (action == _ProfilePhotoSourceAction.delete) {
      final confirmed = await _confirmRemoveProfilePhoto(context, s);
      if (!confirmed || !mounted) return;
      await widget.onAvatarUpdated(null);
      if (mounted) Navigator.of(context).pop();
      return;
    }

    if (!await _ensureProForProfilePhoto(context, ref)) return;
    if (!mounted) return;

    setState(() => _busy = true);
    try {
      final saved = await _pickAndCropProfilePhoto(
        context,
        ref,
        source: action == _ProfilePhotoSourceAction.camera
            ? ImageSource.camera
            : ImageSource.gallery,
      );
      if (saved != null && mounted) {
        _transformCtrl.value = Matrix4.identity();
        setState(() => _avatarPath = saved);
        await widget.onAvatarUpdated(saved);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.parentRef.read(appStringsProvider);
    final screenW = MediaQuery.sizeOf(context).width;
    final currentProfile = UserProfile(
      displayName: widget.initialProfile.displayName,
      avatarPath: _avatarPath,
    );
    final isPreset = LivinAvatarPreset.isPreset(_avatarPath);
    final customPhoto = (!isPreset && _avatarPath != null && _avatarPath!.isNotEmpty)
        ? img_helper.buildCustomCardImageWidget(
            _avatarPath,
            cacheWidth: 1080,
          )
        : null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const Key('profile_photo_viewer_page'),
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            key: const Key('profile_viewer_back_btn'),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          ),
          title: Text(
            s.tr('Foto profil', 'Profile photo'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: [
            IconButton(
              key: const Key('profile_viewer_edit_btn'),
              tooltip: s.tr('Ubah foto profil', 'Edit profile photo'),
              onPressed: _busy ? null : _onEditTap,
              icon: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.edit_outlined, color: Colors.white),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: GestureDetector(
              onDoubleTap: _toggleDoubleTapZoom,
              child: InteractiveViewer(
                transformationController: _transformCtrl,
                minScale: 1.0,
                maxScale: 4.0,
                child: SizedBox(
                  width: screenW,
                  height: double.infinity,
                  child: Center(
                    child: customPhoto != null
                        ? AspectRatio(
                            aspectRatio: 1,
                            child: SizedBox(
                              width: screenW,
                              child: customPhoto,
                            ),
                          )
                        : UserAvatarWidget(
                            profile: currentProfile,
                            size: math.min(screenW * 0.82, 340.0),
                            borderWidth: 2,
                            borderColor: Colors.white.withValues(alpha: 0.25),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet untuk mengganti avatar cepat (3 preset ala Livin'), foto PP galeri/kamera
/// lengkap dengan Full-Screen Viewer ala WhatsApp & crop bulat, serta nama tampilan.
Future<void> showEditProfileSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  final current = ref.read(userProfileProvider);
  final isPro = ref.read(isProPlanProvider);
  final s = ref.read(appStringsProvider);
  final nameCtrl = TextEditingController(text: current.displayName);
  String? draftAvatarPath = current.avatarPath;
  var pickingPhoto = false;
  final initialName = current.displayName.trim();
  String? initialAvatar = current.avatarPath;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final previewProfile = UserProfile(
          displayName:
              nameCtrl.text.trim().isEmpty ? 'Pengguna' : nameCtrl.text.trim(),
          avatarPath: draftAvatarPath,
        );

        bool hasProfileChanges() =>
            nameCtrl.text.trim() != initialName ||
            draftAvatarPath != initialAvatar;

        Future<void> saveProfile() async {
          final finalName = nameCtrl.text.trim().isEmpty
              ? 'fimo by daysheet'
              : nameCtrl.text.trim();
          await ref.read(userProfileProvider.notifier).updateProfile(
                displayName: finalName,
                avatarPath: draftAvatarPath,
                clearAvatar: draftAvatarPath == null,
              );
          showActionFeedback(
            ref,
            ref.read(appStringsProvider).tr(
                  'Profil berhasil disimpan',
                  'Profile saved',
                ),
          );
          if (ctx.mounted) Navigator.pop(ctx);
        }

        /// Menyimpan perubahan foto profil secara langsung (seperti WhatsApp: "Foto profil diperbarui")
        Future<void> applyAvatarImmediately(String? nextPath) async {
          final finalName = nameCtrl.text.trim().isEmpty
              ? (current.displayName.trim().isEmpty
                  ? 'fimo by daysheet'
                  : current.displayName.trim())
              : nameCtrl.text.trim();
          await ref.read(userProfileProvider.notifier).updateProfile(
                displayName: finalName,
                avatarPath: nextPath,
                clearAvatar: nextPath == null,
              );
          draftAvatarPath = nextPath;
          initialAvatar = nextPath;
          if (ctx.mounted) {
            setSheetState(() {});
          }
          showActionFeedback(
            ref,
            nextPath == null
                ? ref.read(appStringsProvider).tr(
                      'Foto profil dihapus',
                      'Profile photo removed',
                    )
                : ref.read(appStringsProvider).tr(
                      'Foto profil diperbarui',
                      'Profile photo updated',
                    ),
            type: nextPath == null
                ? ActionFeedbackType.deleted
                : ActionFeedbackType.success,
          );
        }

        Future<void> pickWithSource(ImageSource source) async {
          if (pickingPhoto) return;
          if (!await _ensureProForProfilePhoto(ctx, ref)) return;
          if (!ctx.mounted) return;
          setSheetState(() => pickingPhoto = true);
          try {
            final saved = await _pickAndCropProfilePhoto(
              ctx,
              ref,
              source: source,
            );
            if (saved != null) {
              await applyAvatarImmediately(saved);
            }
          } finally {
            if (ctx.mounted) {
              setSheetState(() => pickingPhoto = false);
            }
          }
        }

        Future<void> pickFromGallery() => pickWithSource(ImageSource.gallery);

        Future<void> openPhotoSourceOptions() async {
          if (pickingPhoto) return;
          final hasPhoto =
              draftAvatarPath != null && draftAvatarPath!.isNotEmpty;
          final action = await _showProfilePhotoSourceSheet(
            ctx,
            strings: ref.read(appStringsProvider),
            isPro: isPro,
            hasPhoto: hasPhoto,
          );
          if (action == null || !ctx.mounted) return;
          if (action == _ProfilePhotoSourceAction.delete) {
            final confirmed = await _confirmRemoveProfilePhoto(
              ctx,
              ref.read(appStringsProvider),
            );
            if (confirmed && ctx.mounted) {
              await applyAvatarImmediately(null);
            }
            return;
          }
          await pickWithSource(
            action == _ProfilePhotoSourceAction.camera
                ? ImageSource.camera
                : ImageSource.gallery,
          );
        }

        Future<void> onAvatarCircleTap() async {
          if (pickingPhoto) return;
          final hasPhoto =
              draftAvatarPath != null && draftAvatarPath!.isNotEmpty;
          if (!hasPhoto) {
            // Belum ada foto profil -> langsung buka menu Kamera/Galeri ala WhatsApp
            await openPhotoSourceOptions();
            return;
          }
          // Sudah ada foto/avatar -> buka Full-Screen View Foto Profil + ikon Pensil di kanan atas!
          await showProfilePhotoViewer(
            ctx,
            ref,
            profile: previewProfile,
            onAvatarUpdated: applyAvatarImmediately,
          );
        }

        return UnsavedChangesScope(
          hasUnsavedChanges: hasProfileChanges,
          strings: ref.read(appStringsProvider),
          isEdit: true,
          onSave: saveProfile,
          child: KeyboardInsetPadding(
            horizontal: 20,
            top: 4,
            extraBottom: 20,
            child: RepaintBoundary(
              child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Edit Profil & Avatar',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                Center(
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Tooltip(
                        message:
                            (draftAvatarPath != null && draftAvatarPath!.isNotEmpty)
                                ? s.tr(
                                    'Ketuk foto untuk melihat ukuran penuh',
                                    'Tap photo to view full screen',
                                  )
                                : s.tr(
                                    'Ketuk untuk memilih foto profil',
                                    'Tap to choose a profile photo',
                                  ),
                        child: GestureDetector(
                          key: const Key('profile_avatar_tap_target'),
                          behavior: HitTestBehavior.opaque,
                          onTap: pickingPhoto ? null : onAvatarCircleTap,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              UserAvatarWidget(
                                profile: previewProfile,
                                size: 88,
                                borderWidth: 2.5,
                                borderColor:
                                    AppColors.primary.withValues(alpha: 0.45),
                              ),
                              if (pickingPhoto)
                                Container(
                                  width: 88,
                                  height: 88,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.38),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Material(
                        color: isPro
                            ? AppColors.primary
                            : const Color(0xFFD97706),
                        shape: const CircleBorder(),
                        child: InkWell(
                          key: const Key('profile_camera_upload_btn'),
                          customBorder: const CircleBorder(),
                          onTap: pickingPhoto ? null : openPhotoSourceOptions,
                          child: Padding(
                            padding: const EdgeInsets.all(7),
                            child: Icon(
                              isPro
                                  ? Icons.camera_alt_rounded
                                  : Icons.lock_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Pilihan Cepat Avatar',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: LivinAvatarPreset.presets.map((preset) {
                    final selected = draftAvatarPath == preset.id;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: GestureDetector(
                        onTap: () =>
                            setSheetState(() => draftAvatarPath = preset.id),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              alignment: Alignment.bottomRight,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(2.5),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: selected
                                          ? AppColors.primary
                                          : Colors.transparent,
                                      width: 2.4,
                                    ),
                                  ),
                                  child: UserAvatarWidget(
                                    profile: UserProfile(
                                      displayName: preset.label,
                                      avatarPath: preset.id,
                                    ),
                                    size: 52,
                                  ),
                                ),
                                if (selected)
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.check_rounded,
                                      color: Colors.white,
                                      size: 12,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              preset.label,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: selected
                                    ? AppColors.primary
                                    : Theme.of(ctx)
                                        .colorScheme
                                        .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    TextButton.icon(
                      key: const Key('profile_gallery_upload_btn'),
                      onPressed: pickingPhoto ? null : pickFromGallery,
                      icon: const Icon(Icons.photo_library_outlined, size: 17),
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(s.tr('Foto Galeri', 'Gallery Photo')),
                          if (!isPro) ...[
                            const SizedBox(width: 6),
                            const ProLockBadge(compact: true),
                          ],
                        ],
                      ),
                    ),
                    if (draftAvatarPath != null &&
                        draftAvatarPath!.isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.expense,
                        ),
                        onPressed: () =>
                            setSheetState(() => draftAvatarPath = null),
                        icon: const Icon(Icons.delete_outline_rounded, size: 17),
                        label: const Text('Pakai Inisial'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nama Tampilan',
                    hintText: 'Contoh: Dandi Maulana',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: saveProfile,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Simpan Profil'),
                ),
              ],
            ),
          ),
          ),
          ),
        );
      },
    ),
  );

  nameCtrl.dispose();
}
