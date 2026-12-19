import 'package:flutter/material.dart';

import '../widgets/rooster_bank_icon.dart';

class IconCatalog {
  IconCatalog._();

  static const Map<String, IconData> icons = {
    'wallet': Icons.account_balance_wallet_rounded,
    'bank': Icons.account_balance_rounded,
    'cash': Icons.payments_rounded,
    'card': Icons.credit_card_rounded,
    'ewallet': Icons.smartphone_rounded,
    'savings': Icons.savings_rounded,
    'transfer': Icons.swap_horiz_rounded,
    'work': Icons.work_rounded,
    'business': Icons.storefront_rounded,
    'gift': Icons.card_giftcard_rounded,
    'trending': Icons.trending_up_rounded,
    'food': Icons.restaurant_rounded,
    'grocery': Icons.shopping_cart_rounded,
    'home': Icons.home_rounded,
    'bolt': Icons.bolt_rounded,
    'transport': Icons.directions_car_rounded,
    'health': Icons.medical_services_rounded,
    'school': Icons.school_rounded,
    'shopping': Icons.shopping_bag_rounded,
    'coffee': Icons.local_cafe_rounded,
    'movie': Icons.movie_rounded,
    'flight': Icons.flight_rounded,
    'game': Icons.sports_esports_rounded,
    'favorite': Icons.favorite_rounded,
    'category': Icons.category_rounded,
  };

  static const List<int> colorPalette = [
    0xFF0F766E,
    0xFF10B981,
    0xFF2563EB,
    0xFF7C3AED,
    0xFFEC4899,
    0xFFEF4444,
    0xFFF59E0B,
    0xFF06B6D4,
    0xFF4F46E5,
    0xFF64748B,
  ];

  static IconData fromName(String? name) {
    return icons[name] ?? Icons.category_rounded;
  }

  /// Membangun widget ikon dengan dukungan ikon vektor kustom (Celengan Ayam untuk 'savings').
  static Widget buildIcon(
    String? name, {
    double size = 20,
    Color? color,
  }) {
    if (name == 'savings') {
      return RoosterBankIcon(size: size, color: color);
    }
    return Icon(fromName(name), size: size, color: color);
  }
}
