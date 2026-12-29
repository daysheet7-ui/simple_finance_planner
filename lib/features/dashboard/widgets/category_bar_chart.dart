import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/icon_catalog.dart';
import '../../../data/models/finance_models.dart';
import '../../../providers/app_providers.dart';

/// Bar chart batang untuk menampilkan kategori diurutkan dari TERBESAR hingga TERKECIL.
class CategoryRankingBarChart extends StatelessWidget {
  const CategoryRankingBarChart({
    super.key,
    required this.title,
    required this.subtitle,
    required this.items,
    required this.emptyMessage,
    required this.defaultBarColor,
    this.showExpenseSubBadge = false,
  });

  final String title;
  final String subtitle;
  final List<CategoryAmountTotal> items;
  final String emptyMessage;
  final Color defaultBarColor;
  final bool showExpenseSubBadge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topItems = items.take(8).toList();
    final maxAmount =
        topItems.isEmpty ? 1.0 : topItems.first.amount.toDouble();

    return RepaintBoundary(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.bar_chart_rounded,
                        size: 40,
                        color: theme.colorScheme.outline,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        emptyMessage,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              RepaintBoundary(
                child: SizedBox(
                  height: 248,
                  child: BarChart(
                    duration: Duration.zero,
                    BarChartData(
                    maxY: maxAmount * 1.18,
                    minY: 0,
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: maxAmount > 0 ? maxAmount / 4 : 1,
                      getDrawingHorizontalLine: (value) => FlLine(
                        color: theme.dividerColor.withValues(alpha: 0.6),
                        strokeWidth: 1,
                        dashArray: [4, 4],
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    barTouchData: BarTouchData(
                      enabled: true,
                      touchTooltipData: BarTouchTooltipData(
                        tooltipRoundedRadius: 10,
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          final item = topItems[group.x.toInt()];
                          return BarTooltipItem(
                            '${item.category.name}\n${Formatters.rupiah(item.amount)} (${item.percentage.toStringAsFixed(1)}%)',
                            const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          );
                        },
                      ),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 64,
                          getTitlesWidget: (value, meta) {
                            if (value == meta.max) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Text(
                                Formatters.compactRupiah(value.round()),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 10,
                                ),
                                textAlign: TextAlign.right,
                              ),
                            );
                          },
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 68,
                          getTitlesWidget: (value, meta) {
                            final idx = value.toInt();
                            if (idx < 0 || idx >= topItems.length) {
                              return const SizedBox.shrink();
                            }
                            final name = topItems[idx].category.name;
                            final allowTwoLines = topItems.length <= 4;
                            const labelWidth = 68.0;
                            // Miringkan label -38° dengan titik jangkar di kanan-atas tepat di bawah
                            // tengah batang agar tidak pernah saling menumpuk meski ada 7-8 kategori.
                            return SideTitleWidget(
                              meta: meta,
                              space: 6,
                              child: MediaQuery.withClampedTextScaling(
                                maxScaleFactor: 1.15,
                                child: Transform.translate(
                                  offset: const Offset(-labelWidth / 2, 0),
                                  child: Transform.rotate(
                                    angle: -0.66,
                                    alignment: Alignment.topRight,
                                    child: SizedBox(
                                      width: labelWidth,
                                      child: Text(
                                        name,
                                        key: ValueKey<String>(
                                          'category_bar_x_label_$idx',
                                        ),
                                        textAlign: TextAlign.right,
                                        maxLines: allowTwoLines ? 2 : 1,
                                        softWrap: allowTwoLines,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          fontSize: 9.8,
                                          height: 1.15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: List.generate(topItems.length, (i) {
                      final item = topItems[i];
                      final barColor = Color(item.category.colorHex);
                      return BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: item.amount.toDouble(),
                            color: barColor,
                            width: topItems.length <= 4 ? 26 : 18,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                            backDrawRodData: BackgroundBarChartRodData(
                              show: true,
                              toY: maxAmount * 1.18,
                              color: defaultBarColor.withValues(alpha: 0.06),
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),
              ),
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 10),
              // Ranking lengkap terbesar -> terkecil
              ...items.asMap().entries.map((entry) {
                final rank = entry.key + 1;
                final item = entry.value;
                final catColor = Color(item.category.colorHex);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          '#$rank',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: catColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          IconCatalog.fromName(item.category.iconName),
                          size: 16,
                          color: catColor,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 2,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  item.category.name,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (showExpenseSubBadge &&
                                    item.category.expenseSubType != null)
                                  _SubBadge(
                                    subType: item.category.expenseSubType!,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: (item.percentage / 100).clamp(0.0, 1.0),
                                minHeight: 5,
                                color: catColor,
                                backgroundColor:
                                    catColor.withValues(alpha: 0.12),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            Formatters.rupiah(item.amount),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          Text(
                            '${item.percentage.toStringAsFixed(1)}%',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

class _SubBadge extends ConsumerWidget {
  const _SubBadge({required this.subType});
  final String subType;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);
    final isSaving = subType == 'saving';
    final isNeeds = subType == 'needs';
    final color = isSaving
        ? AppColors.saving
        : (isNeeds ? AppColors.needs : AppColors.wants);
    final label = isSaving
        ? s.tr('Tabungan', 'Saving')
        : (isNeeds ? s.tr('Kebutuhan', 'Needs') : s.tr('Keinginan', 'Wants'));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
