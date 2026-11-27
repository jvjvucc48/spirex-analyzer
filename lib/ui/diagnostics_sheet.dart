import 'package:flutter/material.dart';

import '../core/analysis/diagnostics.dart';
import '../core/colors.dart';
import '../core/fonts.dart';
import 'widgets.dart';

/// Bottom sheet showing the full analysis timeline: which stage failed, its
/// error code and the concrete detail — no generic "تحليل غير صالح".
Future<void> showAnalysisDiagnostics(
  BuildContext context, {
  required AnalysisDiagnostics diagnostics,
  required String message,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.bgElevated,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.report_problem_outlined,
                        color: AppColors.orange),
                    const SizedBox(width: 8),
                    ArabicText('تشخيص التحليل',
                        fontSize: 18, weight: FontWeight.w700),
                    const Spacer(),
                  ],
                ),
                const SizedBox(height: 8),
                ArabicText(message, fontSize: 13, color: AppColors.textSecondary),
                const SizedBox(height: 14),
                ...diagnostics.timeline.map(_stageRow),
                const SizedBox(height: 14),
                SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('إغلاق'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _stageRow(StageRecord record) {
  final color = record.ok ? AppColors.greenSecondary : AppColors.redPrimary;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          record.ok ? Icons.check_circle_outline : Icons.cancel_outlined,
          size: 16,
          color: color,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                record.stage.label,
                style: TextStyle(
                  fontFamily: AppFonts.cairoSemiBold,
                  fontSize: 13,
                  color: record.ok ? AppColors.textPrimary : color,
                ),
              ),
              if (record.code != null || record.detail != null)
                Text(
                  [
                    if (record.code != null) record.code!.code,
                    if (record.detail != null) record.detail!,
                  ].join(' · '),
                  style: TextStyle(
                    fontFamily: record.code != null
                        ? AppFonts.chakraSemiBold
                        : AppFonts.cairoRegular,
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ),
        ),
        if (record.tookMs != null)
          Text(
            '${record.tookMs}ms',
            style: const TextStyle(
              fontFamily: AppFonts.chakraMedium,
              fontSize: 10,
              color: AppColors.textDisabled,
            ),
          ),
      ],
    ),
  );
}
