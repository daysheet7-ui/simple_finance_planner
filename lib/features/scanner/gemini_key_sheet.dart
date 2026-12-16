import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/sliding_pill_control.dart';
import '../../providers/app_providers.dart';
import '../../services/receipt_ai_service.dart';

/// Bottom sheet untuk memilih mode Scan Struk (Bawaan Offline Pro vs AI Vision Gemini)
/// serta menyimpan API Key gratis Google AI Studio secara lokal di perangkat user.
Future<bool> showReceiptEngineSettingsSheet(
  BuildContext context,
  WidgetRef ref, {
  bool autoSelectAiOnSave = false,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _ReceiptEngineSheetBody(
      autoSelectAiOnSave: autoSelectAiOnSave,
    ),
  );
  return saved ?? false;
}

class _ReceiptEngineSheetBody extends ConsumerStatefulWidget {
  const _ReceiptEngineSheetBody({
    required this.autoSelectAiOnSave,
  });

  final bool autoSelectAiOnSave;

  @override
  ConsumerState<_ReceiptEngineSheetBody> createState() =>
      _ReceiptEngineSheetBodyState();
}

class _ReceiptEngineSheetBodyState
    extends ConsumerState<_ReceiptEngineSheetBody> {
  late final TextEditingController _keyCtrl;
  late ReceiptScanEngine _selectedEngine;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _keyCtrl = TextEditingController(text: ref.read(geminiApiKeyProvider));
    _selectedEngine = widget.autoSelectAiOnSave
        ? ReceiptScanEngine.aiVision
        : ref.read(receiptScanEngineProvider);
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _openAiStudio() async {
    final uri = Uri.parse(ReceiptAiService.aiStudioKeyUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _save() async {
    final typedKey = _keyCtrl.text.trim();
    final hasBuiltInKey = AppConfig.geminiApiKey.trim().isNotEmpty;

    if (_selectedEngine == ReceiptScanEngine.aiVision &&
        typedKey.isEmpty &&
        !hasBuiltInKey) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Masukkan API Key Gemini terlebih dahulu untuk mengaktifkan mode AI Vision, atau pilih Bawaan (Offline).',
          ),
        ),
      );
      return;
    }

    await ref.read(geminiApiKeyProvider.notifier).setApiKey(typedKey);
    await ref.read(receiptScanEngineProvider.notifier).setEngine(_selectedEngine);

    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final hasBuiltInKey = AppConfig.geminiApiKey.trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Pengaturan Mode Scan Struk',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Pilih cara aplikasi membaca struk belanja. Kamu bisa berpindah kapan saja.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            SlidingPillControl<ReceiptScanEngine>(
              height: 44,
              fontSize: 12.2,
              selectedValue: _selectedEngine,
              options: const [
                SlidingPillOption(
                  value: ReceiptScanEngine.offline,
                  icon: Icons.offline_bolt_rounded,
                  label: 'Bawaan (Offline)',
                ),
                SlidingPillOption(
                  value: ReceiptScanEngine.aiVision,
                  icon: Icons.auto_awesome_rounded,
                  label: 'AI Vision',
                ),
              ],
              onChanged: (engine) => setState(() => _selectedEngine = engine),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkSurfaceElevated
                    : AppColors.skySoftCard,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _selectedEngine == ReceiptScanEngine.offline
                        ? Icons.verified_user_rounded
                        : Icons.auto_awesome_rounded,
                    size: 19,
                    color: _selectedEngine == ReceiptScanEngine.offline
                        ? AppColors.income
                        : AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _selectedEngine == ReceiptScanEngine.offline
                          ? 'Mode Bawaan (100% Offline): Menggunakan kamera bingkai tengah + Auto-Crop & Contrast Boost + Google ML Kit langsung di HP. Gratis selamanya tanpa internet.'
                          : 'Mode AI Vision (Gemini Flash): Membaca struk kusut, tulisan pudar, hingga detail item dengan akurasi ~99%. Butuh internet & API Key gratis Google AI Studio (otomatis fallback ke Offline bila tanpa sinyal).',
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (hasBuiltInKey) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.income.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.income,
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'AI Vision bawaan aplikasi sudah aktif dan siap langsung dipakai tanpa input API Key.',
                        style: TextStyle(
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _keyCtrl,
              obscureText: _obscure,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: hasBuiltInKey
                    ? 'Ganti dengan Gemini API Key Sendiri (Opsional)'
                    : 'Gemini API Key (Opsional untuk AI Vision)',
                hintText: 'AIzaSy...',
                prefixIcon: const Icon(Icons.vpn_key_rounded, size: 19),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_keyCtrl.text.isNotEmpty)
                      IconButton(
                        tooltip: 'Hapus key',
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () => setState(() => _keyCtrl.clear()),
                      ),
                    IconButton(
                      tooltip: _obscure ? 'Tampilkan' : 'Sembunyikan',
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        size: 19,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ],
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _openAiStudio,
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text(
                  'Dapatkan API Key Gratis di Google AI Studio',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            Text(
              'Privasi aman: API Key hanya disimpan secara lokal di HP kamu dan dikirim langsung via HTTPS ke Google Gemini saat mode AI Vision dipakai.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check_rounded, size: 19),
              label: const Text('Simpan Pengaturan Scan'),
            ),
          ],
        ),
      ),
    );
  }
}
