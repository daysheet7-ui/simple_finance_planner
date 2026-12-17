import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/ads_service.dart';

/// Memantau status koneksi internet secara realtime (Wi-Fi / Data Seluler).
/// Banner iklan & notifikasi iklan hanya aktif saat perangkat sedang online.
final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  try {
    final initial = await connectivity.checkConnectivity();
    yield initial.any((c) => c != ConnectivityResult.none);
  } catch (_) {
    yield false;
  }
  yield* connectivity.onConnectivityChanged.map(
    (list) => list.any((c) => c != ConnectivityResult.none),
  );
});

/// Counter refresh manual dari halaman Notifikasi Iklan.
final adsRefreshRevisionProvider = StateProvider<int>((ref) => 0);

/// Feed iklan & promo publik dari `wms.daysheet.id` (otomatis kosong saat offline).
final promoAdsProvider = FutureProvider<AdsFeedResult>((ref) async {
  ref.watch(adsRefreshRevisionProvider);
  final onlineAsync = ref.watch(isOnlineProvider);
  final isOnline = onlineAsync.valueOrNull;
  if (isOnline == false) {
    return const AdsFeedResult(isOnline: false, items: []);
  }
  return AdsService.fetchAds();
});

/// Menyimpan ID iklan yang sudah dilihat pengguna di halaman Notifikasi
/// agar titik badge notifikasi di Beranda otomatis bersih setelah dibaca.
class SeenAdIdsNotifier extends StateNotifier<Set<String>> {
  SeenAdIdsNotifier() : super(const {}) {
    _load();
  }

  static const _prefKey = 'fimo_seen_ad_ids_v1';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_prefKey);
      if (saved != null) {
        state = saved.toSet();
      }
    } catch (_) {}
  }

  Future<void> markAllSeen(Iterable<String> ids) async {
    final incoming = ids.where((e) => e.trim().isNotEmpty).toSet();
    if (incoming.isEmpty) return;
    final next = {...state, ...incoming};
    if (next.length == state.length) return;
    // Batasi maksimal 200 ID terakhir agar SharedPreferences tetap ramping
    final trimmed = next.length > 200
        ? next.toList().sublist(next.length - 200).toSet()
        : next;
    state = trimmed;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefKey, trimmed.toList());
    } catch (_) {}
  }
}

final seenAdIdsProvider =
    StateNotifierProvider<SeenAdIdsNotifier, Set<String>>((ref) {
  return SeenAdIdsNotifier();
});

/// Jumlah notifikasi iklan baru yang belum dibaca saat perangkat online.
final unreadAdsCountProvider = Provider<int>((ref) {
  final ads = ref.watch(promoAdsProvider).valueOrNull;
  if (ads == null || !ads.isOnline) return 0;
  final seen = ref.watch(seenAdIdsProvider);
  return ads.notificationItems.where((ad) => !seen.contains(ad.id)).length;
});
