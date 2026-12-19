import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

/// Pilihan aksi saat pengguna hendak menutup form yang masih memiliki perubahan belum disimpan.
enum UnsavedChangesAction {
  continueEditing,
  discard,
  save,
}

/// Menampilkan dialog konfirmasi modern (3 opsi: Simpan / Lanjut Edit / Buang)
/// ketika pengguna membatalkan input atau edit data sebelum menekan tombol Simpan.
Future<UnsavedChangesAction> showUnsavedChangesDialog(
  BuildContext context, {
  required AppStrings strings,
  required bool isEdit,
  bool showSaveOption = true,
}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;

  final result = await showDialog<UnsavedChangesAction>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
      contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
      actionsPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
      title: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: isDark ? 0.22 : 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.edit_note_rounded,
              color: AppColors.warning,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              isEdit
                  ? strings.tr('Simpan perubahan?', 'Save changes?')
                  : strings.tr('Data belum disimpan', 'Unsaved entry'),
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        isEdit
            ? strings.tr(
                'Perubahan yang kamu ubah belum disimpan. Mau lanjut mengedit, buang perubahan, atau simpan sekarang?',
                'Your edits have not been saved yet. Would you like to keep editing, discard changes, or save now?',
              )
            : strings.tr(
                'Data yang kamu isi belum disimpan. Mau lanjut mengisi, buang, atau simpan sekarang?',
                'Your entry has not been saved yet. Would you like to keep editing, discard, or save now?',
              ),
        style: theme.textTheme.bodyMedium?.copyWith(
          height: 1.42,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      actions: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showSaveOption) ...[
              FilledButton.icon(
                key: const Key('unsaved_dialog_save_btn'),
                onPressed: () => Navigator.pop(ctx, UnsavedChangesAction.save),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(
                  isEdit
                      ? strings.tr('Simpan Perubahan', 'Save Changes')
                      : strings.tr('Simpan Data', 'Save'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('unsaved_dialog_discard_btn'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.expense,
                      side: BorderSide(
                        color: AppColors.expense.withValues(alpha: 0.45),
                      ),
                    ),
                    onPressed: () =>
                        Navigator.pop(ctx, UnsavedChangesAction.discard),
                    child: Text(strings.tr('Buang', 'Discard')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonal(
                    key: const Key('unsaved_dialog_continue_btn'),
                    onPressed: () => Navigator.pop(
                      ctx,
                      UnsavedChangesAction.continueEditing,
                    ),
                    child: Text(strings.tr('Lanjut Edit', 'Keep Editing')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  return result ?? UnsavedChangesAction.continueEditing;
}

/// Pembungkus universal untuk seluruh form input & edit (BottomSheet / Dialog).
/// Menangkap tombol Back Android, swipe-down sheet, klik backdrop, dan `Navigator.maybePop`:
/// - Jika belum ada perubahan (`hasUnsavedChanges() == false`), langsung tutup tanpa dialog.
/// - Jika sudah ada perubahan (`hasUnsavedChanges() == true`), munculkan opsi
///   `Simpan`, `Buang`, atau `Lanjut Edit`.
class UnsavedChangesScope extends StatefulWidget {
  const UnsavedChangesScope({
    super.key,
    required this.hasUnsavedChanges,
    required this.strings,
    required this.child,
    this.isEdit = false,
    this.onSave,
  });

  final bool Function() hasUnsavedChanges;
  final AppStrings strings;
  final bool isEdit;

  /// Callback penyimpanan saat pengguna memilih "Simpan" pada dialog konfirmasi.
  /// Callback bertanggung jawab menjalankan validasi & menutup form bila berhasil.
  final Future<void> Function()? onSave;

  final Widget child;

  @override
  State<UnsavedChangesScope> createState() => _UnsavedChangesScopeState();
}

class _UnsavedChangesScopeState extends State<UnsavedChangesScope> {
  bool _allowPop = false;
  bool _prompting = false;

  Future<void> _handlePopAttempt(bool didPop) async {
    if (didPop || _prompting) return;

    if (!widget.hasUnsavedChanges()) {
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
      return;
    }

    _prompting = true;
    try {
      final action = await showUnsavedChangesDialog(
        context,
        strings: widget.strings,
        isEdit: widget.isEdit,
        showSaveOption: widget.onSave != null,
      );
      if (!mounted) return;

      switch (action) {
        case UnsavedChangesAction.discard:
          setState(() => _allowPop = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          });
        case UnsavedChangesAction.save:
          if (widget.onSave != null) {
            await widget.onSave!();
          }
        case UnsavedChangesAction.continueEditing:
          break;
      }
    } finally {
      _prompting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) => _handlePopAttempt(didPop),
      child: widget.child,
    );
  }
}
