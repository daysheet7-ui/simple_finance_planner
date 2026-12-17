import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';

/// Model item iklan / info promo yang dikelola dari panel admin `wms.daysheet.id`.
class PromoAdItem {
  const PromoAdItem({
    required this.id,
    required this.title,
    required this.description,
    required this.publishedAt,
    this.bannerImageUrl,
    this.actionUrl,
    this.actionLabel,
    this.badge,
    this.priority = 0,
    this.showInBanner = true,
    this.showInNotification = true,
    this.expiresAt,
  });

  final String id;
  final String title;
  final String description;
  final DateTime publishedAt;
  final String? bannerImageUrl;
  final String? actionUrl;
  final String? actionLabel;
  final String? badge;
  final int priority;
  final bool showInBanner;
  final bool showInNotification;
  final DateTime? expiresAt;

  static String? _safeHttps(dynamic raw) {
    final s = raw?.toString().trim() ?? '';
    if (s.isEmpty) return null;
    final uri = Uri.tryParse(s);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    return s;
  }

  static DateTime _parseDate(dynamic raw) {
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(
        raw > 100000000000 ? raw : raw * 1000,
      );
    }
    final s = raw?.toString().trim() ?? '';
    if (s.isNotEmpty) {
      final parsed = DateTime.tryParse(s);
      if (parsed != null) return parsed.toLocal();
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  static PromoAdItem? tryParse(Map<String, dynamic> map) {
    final isActive = map['is_active'] ?? map['isActive'] ?? map['active'] ?? true;
    if (isActive == false || isActive == 0 || isActive == 'false') {
      return null;
    }

    final rawExpires = map['expires_at'] ?? map['expiresAt'];
    DateTime? expiresAt;
    if (rawExpires != null && rawExpires.toString().trim().isNotEmpty) {
      expiresAt = DateTime.tryParse(rawExpires.toString().trim())?.toLocal();
      if (expiresAt != null && expiresAt.isBefore(DateTime.now())) {
        return null;
      }
    }

    final id = (map['id'] ?? '').toString().trim();
    final title = (map['title'] ?? map['judul'] ?? '').toString().trim();
    final desc =
        (map['description'] ?? map['subtitle'] ?? map['deskripsi'] ?? '')
            .toString()
            .trim();
    final banner = _safeHttps(
      map['banner_image_url'] ?? map['banner_url'] ?? map['image_url'],
    );
    if (title.isEmpty && banner == null) return null;

    final publishedAt = _parseDate(
      map['published_at'] ?? map['publishedAt'] ?? map['created_at'],
    );
    final actionUrl = _safeHttps(
      map['action_url'] ?? map['target_url'] ?? map['url'] ?? map['link'],
    );
    final rawActionLabel =
        (map['action_label'] ?? map['cta_label'] ?? '').toString().trim();
    final rawBadge = (map['badge'] ?? map['tag'] ?? '').toString().trim();
    final priority = (map['priority'] as num?)?.toInt() ?? 0;

    final showInBanner =
        (map['show_in_banner'] ?? map['showInBanner'] ?? true) != false;
    final showInNotification =
        (map['show_in_notification'] ?? map['showInNotification'] ?? true) !=
            false;

    return PromoAdItem(
      id: id.isNotEmpty
          ? id
          : '${publishedAt.millisecondsSinceEpoch}_${title.hashCode}',
      title: title.length > 140 ? '${title.substring(0, 140)}…' : title,
      description: desc.length > 420 ? '${desc.substring(0, 420)}…' : desc,
      publishedAt: publishedAt,
      bannerImageUrl: banner,
      actionUrl: actionUrl,
      actionLabel: rawActionLabel.isEmpty ? null : rawActionLabel,
      badge: rawBadge.isEmpty ? null : rawBadge,
      priority: priority,
      showInBanner: showInBanner,
      showInNotification: showInNotification,
      expiresAt: expiresAt,
    );
  }
}

class AdsFeedResult {
  const AdsFeedResult({
    required this.isOnline,
    required this.items,
  });

  final bool isOnline;
  final List<PromoAdItem> items;

  List<PromoAdItem> get bannerItems =>
      items.where((e) => e.showInBanner).toList(growable: false);

  List<PromoAdItem> get notificationItems =>
      items.where((e) => e.showInNotification).toList(growable: false);
}

/// Service pengambilan daftar iklan & info promo dari `wms.daysheet.id`.
/// 100% online-only: saat offline tidak melakukan request jaringan sama sekali
/// dan mengembalikan daftar kosong agar banner tidak muncul & tidak mengganggu.
class AdsService {
  AdsService._();

  static const int _maxFeedBytes = 256 * 1024; // 256 KB batas aman JSON feed

  /// Mengurutkan daftar iklan dari TERBESAR/TERBARU hingga TERKECIL/TERLAMA
  /// (dipakai baik untuk urutan list Notifikasi atas->bawah maupun Banner kiri->kanan).
  static List<PromoAdItem> sortNewestFirst(Iterable<PromoAdItem> raw) {
    final list = raw.toList();
    list.sort((a, b) {
      final byDate = b.publishedAt.compareTo(a.publishedAt);
      if (byDate != 0) return byDate;
      final byPriority = b.priority.compareTo(a.priority);
      if (byPriority != 0) return byPriority;
      return b.id.compareTo(a.id);
    });
    return list;
  }

  /// Parsing JSON dari endpoint `wms.daysheet.id` (mendukung bentuk `{ads: []}`, `{data: []}`, atau `[]`).
  static List<PromoAdItem> parseFeedJson(dynamic decoded) {
    final List<dynamic> rawList;
    if (decoded is List) {
      rawList = decoded;
    } else if (decoded is Map<String, dynamic>) {
      final candidate = decoded['ads'] ?? decoded['data'] ?? decoded['items'];
      rawList = candidate is List ? candidate : const [];
    } else {
      return const [];
    }

    final parsed = <PromoAdItem>[];
    for (final entry in rawList.take(50)) {
      if (entry is Map) {
        final item = PromoAdItem.tryParse(Map<String, dynamic>.from(entry));
        if (item != null) parsed.add(item);
      }
    }
    return sortNewestFirst(parsed);
  }

  static Future<AdsFeedResult> fetchAds() async {
    if (!AppConfig.isAdsFeedConfigured) {
      return const AdsFeedResult(isOnline: false, items: []);
    }

    try {
      final connectivity = await Connectivity().checkConnectivity();
      final online = connectivity.any((c) => c != ConnectivityResult.none);
      if (!online) {
        return const AdsFeedResult(isOnline: false, items: []);
      }

      final uri = Uri.tryParse(AppConfig.adsFeedUrl.trim());
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
        return const AdsFeedResult(isOnline: true, items: []);
      }

      final response = await http
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'Cache-Control': 'no-cache',
            },
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode != 200 ||
          response.bodyBytes.length > _maxFeedBytes) {
        return const AdsFeedResult(isOnline: true, items: []);
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final items = parseFeedJson(decoded);
      return AdsFeedResult(isOnline: true, items: items);
    } catch (_) {
      // Gagal diam-diam bila server belum siap / jaringan lemah agar UX tetap mulus
      return const AdsFeedResult(isOnline: true, items: []);
    }
  }

  static Future<bool> openAdUrl(String? url) async {
    final trimmed = url?.trim() ?? '';
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return false;
    }
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
