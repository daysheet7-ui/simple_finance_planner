import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../providers/app_providers.dart';

/// Horizontal Grouped Bar Chart: Rencana (Anggaran) vs Realisasi untuk Kebutuhan, Keinginan, & Tabungan
/// - Warna batang diambil dari palet biru-hijau brand "Semua Dompet Keuangan" (#0EA5E9 & #10B981)
class PlannedActualBarChart extends ConsumerWidget {
  const PlannedActualBarChart({
    super.key,
    required this.plannedNeeds,
    required this.actualNeeds,
    required this.plannedWants,
    required this.actualWants,
    required this.plannedSavings,
    required this.actualSavings,
    this.hideBalances = false,
    this.onManageBudgetTap,
  });

  final int plannedNeeds;
  final int actualNeeds;
  final int plannedWants;
  final int actualWants;
  final int plannedSavings;
  final int actualSavings;
  final bool hideBalances;
  final VoidCallback? onManageBudgetTap;

  // Warna persis dari gradasi biru-hijau "Semua Dompet Keuangan" (AppColors.brandRight & brandMid)
  static const Color _plannedColor = AppColors.brandRight; // #0EA5E9 Biru Cerah
  static const Color _actualColor = AppColors.brandMid; // #10B981 Hijau Emerald

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final s = ref.watch(appStringsProvider);

    final maxVal = [
      plannedNeeds,
      actualNeeds,
      plannedWants,
      actualWants,
      plannedSavings,
      actualSavings,
    ].fold<int>(0, (prev, el) => math.max(prev, el));

    final hasPlan = plannedNeeds > 0 || plannedWants > 0 || plannedSavings > 0;

    final rows = [
      (s.tr('Kebutuhan', 'Needs'), plannedNeeds, actualNeeds),
      (s.tr('Keinginan', 'Wants'), plannedWants, actualWants),
      (s.tr('Tabungan', 'Savings'), plannedSavings, actualSavings),
    ];

    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
        boxShadow: AppColors.floatingCardShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Judul + tombol pintas Atur Budget
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: _plannedColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.align_horizontal_left_rounded,
                  size: 17,
                  color: _plannedColor,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tr('Kebutuhan, Keinginan & Tabungan', 'Needs, Wants & Savings'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      s.tr(
                        'Perbandingan Rencana (Anggaran) vs Realisasi',
                        'Planned (Budget) vs Actual comparison',
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onManageBudgetTap != null)
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: onManageBudgetTap,
                  child: Text(
                    hasPlan
                        ? s.tr('Anggaran', 'Budget')
                        : s.tr('Atur Rencana', 'Set Plan'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Legend Tengah (Rencana biru & Realisasi hijau emerald)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _LegendItem(
                color: _plannedColor,
                label: s.tr('Rencana', 'Planned'),
              ),
              const SizedBox(width: 20),
              _LegendItem(
                color: _actualColor,
                label: s.tr('Realisasi', 'Actual'),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Area Grafik Batang Horizontal dengan Grid Vertikal
          LayoutBuilder(
            builder: (context, constraints) {
              const labelColWidth = 74.0;
              final plotWidth =
                  (constraints.maxWidth - labelColWidth - 4).clamp(140.0, 900.0);

              return Stack(
                children: [
                  // Garis sumbu kiri & 4 garis grid vertikal halus
                  Positioned(
                    left: labelColWidth,
                    top: 0,
                    bottom: 0,
                    right: 0,
                    child: CustomPaint(
                      painter: _VerticalGridPainter(
                        axisColor: isDark
                            ? Colors.white.withValues(alpha: 0.35)
                            : const Color(0xFF475569),
                        gridColor: isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : const Color(0xFFCBD5E1),
                      ),
                    ),
                  ),
                  Column(
                    children: rows.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final (name, planned, actual) = entry.value;
                      return Padding(
                        padding: EdgeInsets.only(
                          top: idx == 0 ? 10 : 8,
                          bottom: idx == rows.length - 1 ? 10 : 8,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: labelColWidth,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Text(
                                  name,
                                  textAlign: TextAlign.right,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _HorizontalValueBar(
                                    value: planned,
                                    maxValue: maxVal,
                                    plotWidth: plotWidth,
                                    color: _plannedColor,
                                    hideBalances: hideBalances,
                                  ),
                                  const SizedBox(height: 3),
                                  _HorizontalValueBar(
                                    value: actual,
                                    maxValue: maxVal,
                                    plotWidth: plotWidth,
                                    color: _actualColor,
                                    hideBalances: hideBalances,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              );
            },
          ),

          if (!hasPlan) ...[
            const SizedBox(height: 8),
            Text(
              s.tr(
                'Tips: Atur alokasi di menu Anggaran agar batang Rencana (Kebutuhan, Keinginan & Sisa Plafon Tabungan) otomatis terisi.',
                'Tip: Set allocations in the Budget tab so Planned bars (Needs, Wants & Savings) populate automatically.',
              ),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}

class _HorizontalValueBar extends StatelessWidget {
  const _HorizontalValueBar({
    required this.value,
    required this.maxValue,
    required this.plotWidth,
    required this.color,
    required this.hideBalances,
  });

  final int value;
  final int maxValue;
  final double plotWidth;
  final Color color;
  final bool hideBalances;

  @override
  Widget build(BuildContext context) {
    final ratio = maxValue > 0 ? (value / maxValue).clamp(0.0, 1.0) : 0.0;
    final barWidth = value > 0
        ? (plotWidth * ratio).clamp(6.0, plotWidth)
        : 0.0;
    final labelText = hideBalances ? 'Rp ••••' : Formatters.rupiah(value);

    // Estimasi lebar teks nominal untuk menentukan tampil di dalam batang (putih) atau di luar kanan batang
    final estimatedTextWidth = labelText.length * 6.5 + 16;
    final fitsInside = barWidth >= estimatedTextWidth;

    return SizedBox(
      height: 24,
      width: plotWidth,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (barWidth > 0)
            Container(
              width: barWidth,
              height: 23,
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(5),
                ),
              ),
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 8),
              child: fitsInside
                  ? Text(
                      labelText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    )
                  : null,
            ),
          if (!fitsInside)
            Positioned(
              left: barWidth + (barWidth > 0 ? 6 : 6),
              right: 2,
              child: Text(
                labelText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _VerticalGridPainter extends CustomPainter {
  const _VerticalGridPainter({
    required this.axisColor,
    required this.gridColor,
  });

  final Color axisColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final axisPaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset.zero, Offset(0, size.height), axisPaint);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;
    const divisions = 4;
    for (var i = 1; i <= divisions; i++) {
      final x = (size.width / divisions) * i;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _VerticalGridPainter oldDelegate) =>
      oldDelegate.axisColor != axisColor || oldDelegate.gridColor != gridColor;
}
