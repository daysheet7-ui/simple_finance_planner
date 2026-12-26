import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../platform/ios_ui.dart';

/// Footer copyright resmi aplikasi dengan logo DaySheet (hanya di dalam aplikasi, bukan di PDF).
/// Otomatis menyesuaikan kontras teks di atas backdrop Android maupun Apple Finance Clean iOS.
class DaysheetCopyrightFooter extends StatelessWidget {
  const DaysheetCopyrightFooter({
    super.key,
    this.showSubtitle = false,
  });

  final bool showSubtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isIosLight = AppPlatform.isIosUi(context) && !isDark;
    final primaryTextColor = isIosLight
        ? const Color(0xFF475569)
        : Colors.white.withValues(alpha: 0.94);
    final secondaryTextColor = isIosLight
        ? const Color(0xFF64748B)
        : Colors.white.withValues(alpha: 0.78);
    final year = DateTime.now().year;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: isIosLight
                        ? Border.all(
                            color: Colors.black.withValues(alpha: 0.08),
                          )
                        : null,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(
                    'assets/images/daysheet_logo.png',
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Copyright © $year daysheet.id',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: primaryTextColor,
                    ),
                  ),
                ),
              ],
            ),
            if (showSubtitle) ...[
              const SizedBox(height: 3),
              Text(
                '${AppConfig.appName} • All rights reserved',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: secondaryTextColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
