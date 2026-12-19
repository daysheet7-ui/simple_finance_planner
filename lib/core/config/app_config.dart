/// Konfigurasi terpusat untuk layanan opsional saat ONLINE.
///
/// Aplikasi berjalan 100% offline dengan SQLite lokal.
/// Saat online, aplikasi dapat terhubung secara opsional ke:
/// 1. Cloudflare R2 / WMS (`dl.daysheet.id` / `wms.daysheet.id`) untuk cek & unduh pembaruan APK
///    tanpa bergantung pada repository GitHub (aman saat repo GitHub di-private).
/// 2. Panel iklan & info promo (`wms.daysheet.id`) untuk notifikasi iklan dan banner profil.
/// 3. Pencatatan metadata device anonim ke Supabase (lihat docs/supabase_setup.sql).
///
/// Seluruh endpoint dapat di-override saat build lewat `env.local.json` (`--dart-define-from-file`):
/// - `UPDATE_MANIFEST_URL` (default: `https://dl.daysheet.id/fimo/version.json`)
/// - `UPDATE_MANIFEST_FALLBACK_URL` (default: `https://wms.daysheet.id/api/public/fimo/version.json`)
/// - `ADS_FEED_URL` (default: `https://wms.daysheet.id/api/public/fimo/ads`)
/// - `SUPABASE_URL`, `SUPABASE_ANON_KEY`
class AppConfig {
  AppConfig._();

  static const String appName = 'fimo by daysheet';
  static const String appTagline = 'Plan your month. • Financial Monthly Planner';

  /// Baseline internal Android `versionCode` sebelum sistem tampilan "Sub Versi 0001".
  /// Android wajib menaikkan `versionCode` secara monoton (`5030`, `5031`, ...) agar update
  /// menimpa aplikasi lama tanpa uninstall, sementara di UI ditampilkan rapi sebagai
  /// `Sub Versi 0001`, `Sub Versi 0002`, dst.
  static const int subVersionBaseBuild = 5029;

  /// Mengubah build number internal (mis. 5030) menjadi kode 4 digit `0001`, `0002`, dst.
  static String formatSubVersionCode(
    int buildNumber, {
    String? explicitSubVersion,
  }) {
    final trimmed = explicitSubVersion?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      final parsed = int.tryParse(trimmed);
      if (parsed != null && parsed > 0) {
        return parsed.toString().padLeft(4, '0');
      }
      return trimmed;
    }
    final seq = buildNumber > subVersionBaseBuild
        ? (buildNumber - subVersionBaseBuild)
        : (buildNumber > 0 ? buildNumber : 1);
    return seq.toString().padLeft(4, '0');
  }

  /// Label tampilan ramah pengguna: `Sub Versi 0001` (ID) / `Sub Version 0001` (EN).
  static String formatSubVersionLabel(
    int buildNumber, {
    String? explicitSubVersion,
    bool isEn = false,
  }) {
    final code = formatSubVersionCode(
      buildNumber,
      explicitSubVersion: explicitSubVersion,
    );
    return isEn ? 'Sub Version $code' : 'Sub Versi $code';
  }

  /// Format lengkap versi aplikasi: `v1.1.0 • Sub Versi 0001`.
  static String formatFullVersion(
    String version,
    int buildNumber, {
    String? explicitSubVersion,
    bool isEn = false,
  }) {
    final cleanVer = version.startsWith('v') ? version : 'v$version';
    final sub = formatSubVersionLabel(
      buildNumber,
      explicitSubVersion: explicitSubVersion,
      isEn: isEn,
    );
    return '$cleanVer • $sub';
  }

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

  /// URL manifest update utama via Cloudflare Worker + R2 (`wms.daysheet.id`, bebas GitHub private!)
  static const String updateManifestUrl = String.fromEnvironment(
    'UPDATE_MANIFEST_URL',
    defaultValue: 'https://wms.daysheet.id/api/public/fimo/version.json',
  );

  /// URL manifest update cadangan opsional (dapat diisi lewat env.local.json bila dibutuhkan)
  static const String updateManifestFallbackUrl = String.fromEnvironment(
    'UPDATE_MANIFEST_FALLBACK_URL',
    defaultValue: '',
  );

  /// URL feed iklan & promo publik dari panel admin `wms.daysheet.id` (hanya diakses saat online)
  static const String adsFeedUrl = String.fromEnvironment(
    'ADS_FEED_URL',
    defaultValue: 'https://wms.daysheet.id/api/public/fimo/ads',
  );

  /// URL halaman informasi & fallback upgrade paket Pro fimo by daysheet
  static const String proUpgradeUrl = String.fromEnvironment(
    'PRO_UPGRADE_URL',
    defaultValue: 'https://daysheet.id',
  );

  /// URL konfigurasi harga & promo fimo Pro yang dikelola dari panel admin `wms.daysheet.id`
  /// (termasuk mode Bayar Seikhlasnya / Pay What You Want & minimal harga Lynk.id).
  static const String proConfigUrl = String.fromEnvironment(
    'PRO_CONFIG_URL',
    defaultValue: 'https://wms.daysheet.id/api/public/fimo/pro-config',
  );

  /// URL inisiasi checkout Pro lewat backend `wms.daysheet.id` (server-side Lynk.id Open API).
  /// CATATAN KEAMANAN: `LYNK_API_KEY` & `LYNK_MERCHANT_KEY` HANYA disimpan di secret server WMS,
  /// tidak pernah dimasukkan ke kode aplikasi Flutter / APK.
  static const String proCheckoutUrl = String.fromEnvironment(
    'PRO_CHECKOUT_URL',
    defaultValue: 'https://wms.daysheet.id/api/public/fimo/pro-checkout',
  );

  /// URL daftar metode bayar aktif dari Lynk.id Open API via `wms.daysheet.id` (QRIS, VA, E-Wallet).
  static const String proPaymentMethodsUrl = String.fromEnvironment(
    'PRO_PAYMENT_METHODS_URL',
    defaultValue: 'https://wms.daysheet.id/api/public/fimo/payment-methods',
  );

  /// URL verifikasi status pembayaran & aktivasi lisensi fimo Pro (email / kode lisensi / install_id).
  static const String proVerifyUrl = String.fromEnvironment(
    'PRO_VERIFY_URL',
    defaultValue: 'https://wms.daysheet.id/api/public/fimo/verify-pro',
  );

  /// URL sinkronisasi statistik install perangkat anonim (Free vs Pro, tipe HP, Sub Versi)
  /// melalui 1 pintu aman `wms.daysheet.id` tanpa perlu menanam kunci Supabase di APK.
  static const String deviceSyncUrl = String.fromEnvironment(
    'DEVICE_SYNC_URL',
    defaultValue: 'https://wms.daysheet.id/api/public/fimo/device-sync',
  );

  static bool _isSecureHttpsUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  static bool get isSupabaseConfigured =>
      _isSecureHttpsUrl(supabaseUrl) && supabaseAnonKey.trim().isNotEmpty;

  static bool get isDeviceSyncConfigured => _isSecureHttpsUrl(deviceSyncUrl);

  static bool get isUpdateCheckerConfigured =>
      _isSecureHttpsUrl(updateManifestUrl) ||
      _isSecureHttpsUrl(updateManifestFallbackUrl);

  static bool get isAdsFeedConfigured => _isSecureHttpsUrl(adsFeedUrl);

  static bool get isProApiConfigured =>
      _isSecureHttpsUrl(proConfigUrl) && _isSecureHttpsUrl(proVerifyUrl);
}
