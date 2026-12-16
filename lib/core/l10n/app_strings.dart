import 'package:flutter/material.dart';

/// Bahasa tampilan aplikasi (100% offline, instant switch tanpa restart).
enum AppLanguage { id, en }

class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;

  bool get isEn => language == AppLanguage.en;

  Locale get locale =>
      isEn ? const Locale('en', 'US') : const Locale('id', 'ID');

  /// Helper ringkas terjemahan 2 bahasa (Indonesia & English)
  String tr(String idText, String enText) => isEn ? enText : idText;
}
