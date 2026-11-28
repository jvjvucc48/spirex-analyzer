import 'dart:math' as math;

import '../../models.dart';

/// Result of the market-data quality gate. If [valid] is false the pipeline must
/// stop with DATA_INVALID and never ask the AI for a trade.
class DataQualityReport {
  const DataQualityReport({
    required this.valid,
    required this.issues,
    required this.score,
    required this.hasVolume,
    required this.freshness,
  });

  final bool valid;
  final List<String> issues;
  final int score; // 0..100
  final bool hasVolume;
  final Duration? freshness;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'valid': valid,
        'score': score,
        'issues': issues,
        'hasVolume': hasVolume,
        'freshnessSeconds': freshness?.inSeconds,
      };
}

/// Validates candles before any analysis: ordering, duplicates, gaps, OHLC
/// consistency, freshness and volume availability.
class DataQualityChecker {
  DataQualityChecker._();

  static DataQualityReport check({
    required List<Candle> candles,
    required String timeframe,
    required double price,
    bool requireVolume = true,
    DateTime? now,
  }) {
    final issues = <String>[];
    var score = 100;
    final current = (now ?? DateTime.now()).toUtc();

    if (candles.isEmpty) {
      return const DataQualityReport(
        valid: false,
        issues: ['لا توجد شموع'],
        score: 0,
        hasVolume: false,
        freshness: null,
      );
    }
    if (candles.length < 60) {
      issues.add('عدد الشموع غير كافٍ (${candles.length} < 60)');
      score -= 40;
    }

    final interval = timeframeToDuration(timeframe);
    Duration? freshness;
    var duplicates = 0;
    var gaps = 0;
    var badOhlc = 0;
    var volumeSamples = 0;
    var futureCandles = 0;

    for (var i = 0; i < candles.length; i++) {
      final candle = candles[i];
      final prev = i == 0 ? null : candles[i - 1];

      if (candle.openTime.isAfter(current.add(const Duration(minutes: 2)))) {
        futureCandles++;
      }

      if (prev != null) {
        if (!candle.openTime.isAfter(prev.openTime)) {
          duplicates++;
        } else {
          final delta = candle.openTime.difference(prev.openTime);
          if (delta > interval * 3) gaps++;
        }
      }
      if (!_finite(candle.open) ||
          !_finite(candle.high) ||
          !_finite(candle.low) ||
          !_finite(candle.close)) {
        badOhlc++;
        continue;
      }
      if (candle.high < candle.low ||
          candle.high < math.max(candle.open, candle.close) ||
          candle.low > math.min(candle.open, candle.close)) {
        badOhlc++;
      }
      if (candle.volume > 0) volumeSamples++;
    }

    // Ordering must be strictly ascending; duplicates mean a broken feed.
    if (duplicates > 0) {
      issues.add('ترتيب الشموع غير تصاعدي أو يوجد تكرار ($duplicates)');
      score -= 30;
    }
    if (badOhlc > 0) {
      issues.add('قيم OHLC غير متسقة ($badOhlc شمعة)');
      score -= 35;
    }
    if (futureCandles > 0) {
      issues.add('تحتوي البيانات على طوابع زمنية مستقبلية ($futureCandles شمعة)');
      score -= 35;
    }
    if (gaps > math.max(2, candles.length ~/ 20)) {
      issues.add('فجوات زمنية غير مبررة ($gaps)');
      score -= 20;
    }

    final last = candles.last;
    freshness = current.difference(last.openTime);
    if (freshness > interval * 4) {
      issues.add('الشموع ليست حديثة (${freshness.inMinutes} دقيقة)');
      score -= 45;
    }

    if (!price.isFinite || price <= 0) {
      issues.add('السعر غير صالح');
      score -= 30;
    } else {
      final drift = (price - last.close).abs() / price;
      if (drift > 0.05) {
        issues.add('انحراف السعر عن آخر شمعة ${(drift * 100).toStringAsFixed(1)}%');
        score -= 10;
      }
    }

    final hasVolume =
        volumeSamples > candles.length * 0.8 && last.volume > 0;
    if (requireVolume && !hasVolume) {
      issues.add('بيانات الحجم غير متاحة');
      score -= 5;
    }

    return DataQualityReport(
      valid: issues.isEmpty,
      issues: List<String>.unmodifiable(issues),
      score: score.clamp(0, 100).toInt(),
      hasVolume: hasVolume,
      freshness: freshness,
    );
  }

  static bool _finite(double value) => value.isFinite;

  static Duration timeframeToDuration(String timeframe) {
    final match = RegExp(r'^(\d+)([mhd])$').firstMatch(timeframe);
    if (match == null) return const Duration(hours: 1);
    final value = int.parse(match.group(1)!);
    return switch (match.group(2)) {
      'm' => Duration(minutes: value),
      'h' => Duration(hours: value),
      _ => Duration(days: value),
    };
  }
}
