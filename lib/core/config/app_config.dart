/// Konfigurasi terpusat untuk layanan opsional saat ONLINE.
///
/// Aplikasi berjalan 100% offline dengan SQLite lokal.
/// Isi konfigurasi di bawah ini saat Anda siap mengaktifkan:
/// 1. Pencatatan metadata device ke Supabase (lihat docs/supabase_setup.sql)
/// 2. Notifikasi update versi via GitHub Releases (lihat docs/version.json)
///
/// Anda juga bisa mengirim nilai ini saat build menggunakan --dart-define:
/// flutter build apk --release \
///   --dart-define=SUPABASE_URL=https://xxx.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=eyJ... \
///   --dart-define=UPDATE_MANIFEST_URL=https://raw.githubusercontent.com/.../version.json
class AppConfig {
  AppConfig._();

  static const String appName = 'Simple Financial Planner';

  /// URL project Supabase Anda (contoh: https://abcdefgh.supabase.co)
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  /// Anon / Publishable Key Supabase Anda
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  /// URL raw file version.json (misalnya dari GitHub repo / GitHub Releases)
  /// Contoh: https://raw.githubusercontent.com/daysheet7-ui/simple_finance_planner/main/docs/version.json
  static const String updateManifestUrl = String.fromEnvironment(
    'UPDATE_MANIFEST_URL',
    defaultValue:
        'https://raw.githubusercontent.com/daysheet7-ui/simple_finance_planner/main/docs/version.json',
  );

  static bool _isSecureHttpsUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  static bool get isSupabaseConfigured =>
      _isSecureHttpsUrl(supabaseUrl) && supabaseAnonKey.trim().isNotEmpty;

  static bool get isUpdateCheckerConfigured =>
      _isSecureHttpsUrl(updateManifestUrl);
}
