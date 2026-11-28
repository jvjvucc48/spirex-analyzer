import 'package:flutter/material.dart';

import '../core/colors.dart';
import '../core/fonts.dart';
import 'widgets.dart';

/// History screen: each saved read shows direction, grade, playbook and how it
/// contributed to the streak (green up = win, red down = loss).
class HistoryTab extends StatelessWidget {
  const HistoryTab({
    super.key,
    required this.items,
    this.onOpen,
    this.onMarkOutcome,
    this.onClear,
  });

  final List<Map<String, dynamic>>? items;
  final ValueChanged<Map<String, dynamic>>? onOpen;
  final void Function(String id, bool win)? onMarkOutcome;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final history = items ?? const <Map<String, dynamic>>[];
    return ListView(
      padding: const EdgeInsets.only(bottom: 24, top: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Row(
            children: [
              ArabicText('السجل', fontSize: 24, weight: FontWeight.w700),
              const Spacer(),
              if (history.isNotEmpty)
                IconButton(
                  onPressed: onClear,
                  icon: const Icon(Icons.delete_outline,
                      color: AppColors.textSecondary),
                  tooltip: 'مسح السجل',
                ),
            ],
          ),
        ),
        if (history.isEmpty)
          Padding(
            padding: const EdgeInsets.all(30),
            child: Column(
              children: [
                const Icon(Icons.history,
                    size: 42, color: AppColors.textDisabled),
                const SizedBox(height: 12),
                ArabicText('لم تحفظ أي تحليل بعد.',
                    fontSize: 13, color: AppColors.textMuted),
              ],
            ),
          )
        else
          ...history.map((item) => _HistoryRow(
                item: item,
                onOpen: onOpen,
                onMarkOutcome: onMarkOutcome,
              )),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.item,
    this.onOpen,
    this.onMarkOutcome,
  });

  final Map<String, dynamic> item;
  final ValueChanged<Map<String, dynamic>>? onOpen;
  final void Function(String id, bool win)? onMarkOutcome;

  @override
  Widget build(BuildContext context) {
    final decision = item['decision']?.toString();
    final grade = item['grade']?.toString();
    final playbook = item['playbook']?.toString() ?? '';
    final win = item['win'];
    final createdAt = DateTime.tryParse(item['createdAt']?.toString() ?? '');
    final id = item['id']?.toString() ?? item['createdAt']?.toString() ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      child: GestureDetector(
        onTap: onOpen == null ? null : () => onOpen!(item),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderSoft),
          ),
          child: Row(
            children: [
              DirectionBadge(decision: decision, small: true),
              const SizedBox(width: 6),
              GradeBadge(grade: grade, small: true),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${item['symbol'] ?? ''} · ${item['timeframe'] ?? ''}',
                          style: const TextStyle(
                            fontFamily: AppFonts.chakraSemiBold,
                            fontSize: 13,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const Spacer(),
                        if (win is bool)
                          Icon(
                            win ? Icons.arrow_upward : Icons.arrow_downward,
                            size: 14,
                            color: win
                                ? AppColors.greenSecondary
                                : AppColors.redPrimary,
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (playbook.isNotEmpty)
                          Expanded(
                            child: ArabicText(playbook,
                                fontSize: 11,
                                color: AppColors.goldPrimary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          )
                        else
                          const Spacer(),
                        if (createdAt != null)
                          ArabicText(relativeTimeArabic(createdAt),
                              fontSize: 10, color: AppColors.textMuted),
                      ],
                    ),
                  ],
                ),
              ),
              if (onMarkOutcome != null) ...[
                const SizedBox(width: 6),
                PopupMenuButton<String>(
                  tooltip: 'تسجيل النتيجة',
                  icon: const Icon(Icons.more_vert,
                      size: 18, color: AppColors.textMuted),
                  onSelected: (value) => onMarkOutcome!(id, value == 'win'),
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'win', child: Text('نجاح')),
                    PopupMenuItem(value: 'loss', child: Text('خسارة')),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
