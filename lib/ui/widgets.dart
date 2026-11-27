import 'package:flutter/material.dart';

import '../core/colors.dart';
import '../core/fonts.dart';

/// Renders text in ChakraPetch — for ALL numbers, prices, percentages,
/// timestamps and English text. Prices use ChakraPetch-Bold.
class NumberText extends StatelessWidget {
  const NumberText(this.text,
      {super.key,
      this.fontSize = 14,
      this.color = AppColors.textPrimary,
      this.weight = FontWeight.w700,
      this.letterSpacing});

  final String text;
  final double fontSize;
  final Color color;
  final FontWeight weight;
  final double? letterSpacing;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontFamily: AppFonts.chakraBold,
          fontSize: fontSize,
          fontWeight: weight,
          color: color,
          letterSpacing: letterSpacing,
        ),
      );
}

/// Renders Arabic text in one of the Cairo weights.
class ArabicText extends StatelessWidget {
  const ArabicText(this.text,
      {super.key,
      this.fontSize = 14,
      this.color,
      this.weight = FontWeight.w400,
      this.textAlign,
      this.maxLines,
      this.overflow});

  final String text;
  final double fontSize;
  final Color? color;
  final FontWeight weight;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) => Text(
        text,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
        style: TextStyle(
          fontFamily: switch (weight) {
            FontWeight.w900 => AppFonts.cairoBlack,
            FontWeight.w800 => AppFonts.cairoExtraBold,
            FontWeight.w700 => AppFonts.cairoBold,
            FontWeight.w600 => AppFonts.cairoSemiBold,
            _ => AppFonts.cairoRegular,
          },
          fontSize: fontSize,
          fontWeight: weight,
          color: color,
        ),
      );
}

/// BUY (green) / SELL (red) / WAIT (gold) — radius 8, Cairo-Bold 14.
class DirectionBadge extends StatelessWidget {
  const DirectionBadge({super.key, required this.decision, this.small = false});

  final String? decision;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final value = (decision ?? '').toUpperCase();
    final (Color background, Color foreground, String label) = switch (value) {
      'BUY' => (AppColors.greenPrimary, AppColors.textOnGreen, 'BUY'),
      'SELL' => (AppColors.redPrimary, Colors.white, 'SELL'),
      'WAIT' => (AppColors.goldPrimary, Colors.black, 'WAIT'),
      _ => (AppColors.bgSurface, AppColors.textSecondary, 'انتظار'),
    };
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: small ? 8 : 12, vertical: small ? 3 : 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppFonts.cairoBold,
          fontSize: small ? 12 : 14,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}

/// Grade A (bright gold) / B (muted gold) — radius 6.
class GradeBadge extends StatelessWidget {
  const GradeBadge({super.key, required this.grade, this.small = false});

  final String? grade;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final value = (grade ?? '').toUpperCase();
    final (Color background, Color foreground, String label) = switch (value) {
      'A' => (AppColors.goldBright, Colors.black, 'A'),
      'B' => (AppColors.goldPrimary, Colors.white, 'B'),
      _ => (AppColors.bgSurface, AppColors.textMuted, '—'),
    };
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: small ? 8 : 10, vertical: small ? 3 : 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppFonts.chakraBold,
          fontSize: small ? 12 : 14,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}

/// Small pill chip for confidence / playbook / misc tags.
class InfoChip extends StatelessWidget {
  const InfoChip({
    super.key,
    required this.label,
    this.icon,
    this.color = AppColors.greenSecondary,
    this.background,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final Color? background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: background ?? color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.35), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontFamily: AppFonts.cairoSemiBold,
                fontSize: 12,
                color: color,
              ),
            ),
          ],
        ),
      );
}

/// Standard card container: bgCard, 1px green border at 30%, radius 20.
class SpirexCard extends StatelessWidget {
  const SpirexCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        padding: padding,
        decoration: BoxDecoration(
          color: AppColors.bgCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: borderColor ?? AppColors.borderGreen,
            width: 1,
          ),
        ),
        child: child,
      );
}

/// Plan row inside the result card: Arabic label (Cairo 12 muted) + value in
/// ChakraPetch-Bold 16.
class PlanRow extends StatelessWidget {
  const PlanRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.trailing,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              child: ArabicText(label,
                  fontSize: 12, color: AppColors.textMuted),
            ),
            if (trailing != null) ...[trailing!, const SizedBox(width: 8)],
            NumberText(value,
                fontSize: 16,
                color: valueColor ?? AppColors.textPrimary),
          ],
        ),
      );
}

/// Formats a number with thousands separators for ChakraPetch display.
String formatNumber(double value, {int decimals = 2}) {
  final fixed = value.toStringAsFixed(decimals);
  final parts = fixed.split('.');
  final buffer = StringBuffer();
  final digits = parts[0];
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return parts.length > 1 ? '$buffer.${parts[1]}' : buffer.toString();
}

/// Arabic relative time: "منذ 3 ثوانٍ", "منذ 24 دقيقة", "منذ 2 ساعة", "منذ 5 أيام".
String relativeTimeArabic(DateTime time, {DateTime? now}) {
  final current = (now ?? DateTime.now()).toUtc();
  final difference = current.difference(time.toUtc());
  if (difference.inSeconds < 60) return 'منذ ${difference.inSeconds} ثوانٍ';
  if (difference.inMinutes < 60) return 'منذ ${difference.inMinutes} دقيقة';
  if (difference.inHours < 24) return 'منذ ${difference.inHours} ساعة';
  return 'منذ ${difference.inDays} يوم';
}
