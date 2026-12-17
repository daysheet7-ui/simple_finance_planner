import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CustomCardDesign {
  const CustomCardDesign({
    required this.id,
    required this.name,
    required this.imagePath,
    this.defaultTopLabel,
    this.defaultBadgeLabel,
  });

  final String id;
  final String name;
  final String imagePath;
  final String? defaultTopLabel;
  final String? defaultBadgeLabel;

  CustomCardDesign copyWith({
    String? name,
    String? imagePath,
    String? defaultTopLabel,
    String? defaultBadgeLabel,
  }) {
    return CustomCardDesign(
      id: id,
      name: name ?? this.name,
      imagePath: imagePath ?? this.imagePath,
      defaultTopLabel: defaultTopLabel ?? this.defaultTopLabel,
      defaultBadgeLabel: defaultBadgeLabel ?? this.defaultBadgeLabel,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'imagePath': imagePath,
        if (defaultTopLabel != null && defaultTopLabel!.trim().isNotEmpty)
          'defaultTopLabel': defaultTopLabel!.trim(),
        if (defaultBadgeLabel != null && defaultBadgeLabel!.trim().isNotEmpty)
          'defaultBadgeLabel': defaultBadgeLabel!.trim(),
      };

  factory CustomCardDesign.fromJson(Map<String, dynamic> json) {
    return CustomCardDesign(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Kartu Custom',
      imagePath: (json['imagePath'] as String?) ?? '',
      defaultTopLabel: json['defaultTopLabel'] as String?,
      defaultBadgeLabel: json['defaultBadgeLabel'] as String?,
    );
  }
}

final customCardDesignsProvider =
    StateNotifierProvider<CustomCardDesignsNotifier, List<CustomCardDesign>>(
  (ref) => CustomCardDesignsNotifier(),
);

class CustomCardDesignsNotifier extends StateNotifier<List<CustomCardDesign>> {
  CustomCardDesignsNotifier() : super(const []) {
    _load();
  }

  static const _prefsKey = 'custom_card_designs_v1';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final parsed = decoded
          .whereType<Map<String, dynamic>>()
          .map(CustomCardDesign.fromJson)
          .where((d) => d.id.isNotEmpty && d.imagePath.isNotEmpty)
          .toList();
      if (mounted) state = parsed;
    } catch (_) {
      // Abaikan jika prefs korup
    }
  }

  Future<void> _save(List<CustomCardDesign> list) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode(list.map((d) => d.toJson()).toList()),
    );
  }

  Future<CustomCardDesign> addOrUpdateDesign({
    required String name,
    required String imagePath,
    String? id,
    String? defaultTopLabel,
    String? defaultBadgeLabel,
  }) async {
    final cleanName = name.trim().isEmpty ? 'Kartu Custom' : name.trim();
    final existingIdx = id != null
        ? state.indexWhere((d) => d.id == id)
        : state.indexWhere((d) => d.imagePath == imagePath);

    final next = [...state];
    final item = CustomCardDesign(
      id: existingIdx >= 0
          ? next[existingIdx].id
          : (id ?? 'custom_${DateTime.now().millisecondsSinceEpoch}'),
      name: cleanName,
      imagePath: imagePath,
      defaultTopLabel: defaultTopLabel?.trim(),
      defaultBadgeLabel: defaultBadgeLabel?.trim(),
    );
    if (existingIdx >= 0) {
      next[existingIdx] = item;
    } else {
      next.insert(0, item);
    }
    state = next;
    await _save(next);
    return item;
  }

  Future<void> renameDesign(String id, String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return;
    final next = [
      for (final d in state)
        if (d.id == id) d.copyWith(name: clean) else d,
    ];
    state = next;
    await _save(next);
  }

  Future<void> removeDesign(String id) async {
    final next = state.where((d) => d.id != id).toList();
    state = next;
    await _save(next);
  }
}
