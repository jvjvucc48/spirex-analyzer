import 'package:flutter/material.dart';

import '../core/colors.dart';
import '../core/fonts.dart';
import '../models.dart';
import '../services/playbook_service.dart';
import 'widgets.dart';

/// Playbook screen: the winning streak on top, then every named setup with win
/// rate, times used and average R:R — all derived from saved history.
class PlaybookTab extends StatelessWidget {
  const PlaybookTab({super.key, required this.history});

  final List<Map<String, dynamic>> history;

  @override
  Widget build(BuildContext context) {
    final stats = PlaybookService.computeStats(history);
    final streak = PlaybookService.computeStreak(history);
    return ListView(
      padding: const EdgeInsets.only(bottom: 24, top: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Row(
            children: [
              ArabicText('Playbook', fontSize: 24, weight: FontWeight.w700),
              const Spacer(),
              const Icon(Icons.auto_awesome, color: AppColors.goldPrimary),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SpirexCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Text('🔥', style: TextStyle(fontSize: 26)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ArabicText(
                        streak == 1
                            ? 'صفقة متتالية ناجحة'
                            : '${_arabicDigits(streak)} صفقات متتالية ناجحة',
                        fontSize: 16,
                        weight: FontWeight.w700,
                      ),
                      const SizedBox(height: 2),
                      ArabicText('تُصفَّر عند أول WAIT أو خسارة',
                          fontSize: 11, color: AppColors.textMuted),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: ArabicText('الأنماط المتكررة',
              fontSize: 14, color: AppColors.textMuted, weight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        ...stats.map((stat) => _PlaybookRow(stat: stat)),
      ],
    );
  }

  static String _arabicDigits(int value) {
    const western = '0123456789';
    const eastern = '٠١٢٣٤٥٦٧٨٩';
    final buffer = StringBuffer();
    for (final char in value.toString().split('')) {
      final index = western.indexOf(char);
      buffer.write(index >= 0 ? eastern[index] : char);
    }
    return buffer.toString();
  }
}

class _PlaybookRow extends StatelessWidget {
  const _PlaybookRow({required this.stat});

  final PlaybookStat stat;

  @override
  Widget build(BuildContext context) {
    final noData = stat.timesUsed == 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.bgCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderSoft),
        ),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 34,
              decoration: BoxDecoration(
                color: noData
                    ? AppColors.textDisabled
                    : stat.winRate >= 50
                        ? AppColors.greenSecondary
                        : AppColors.orange,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stat.name,
                    style: const TextStyle(
                      fontFamily: AppFonts.chakraSemiBold,
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  ArabicText(
                    noData
                        ? 'لا يوجد نمط محدد بعد'
                        : '${stat.timesUsed} مرة · متوسط R:R ${stat.avgRiskReward.toStringAsFixed(1)}',
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
            Text(
              noData ? '—' : '${stat.winRate.toStringAsFixed(0)}%',
              style: TextStyle(
                fontFamily: AppFonts.chakraBold,
                fontSize: 16,
                color: noData
                    ? AppColors.textDisabled
                    : stat.winRate >= 50
                        ? AppColors.greenSecondary
                        : AppColors.orange,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
