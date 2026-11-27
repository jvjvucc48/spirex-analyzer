import '../models.dart';

class DataQualityReport {
  const DataQualityReport({required this.valid, required this.score,
    required this.errors, required this.warnings, required this.candleCount});
  final bool valid;
  final int score;
  final List<String> errors, warnings;
  final int candleCount;
}

class DataQualityService {
  const DataQualityService();

  DataQualityReport validate(List<Candle> candles, {int minimumCandles = 30,
    Duration? expectedInterval}) {
    if (minimumCandles < 0) throw ArgumentError.value(minimumCandles, 'minimumCandles');
    if (expectedInterval != null && expectedInterval <= Duration.zero) {
      throw ArgumentError.value(expectedInterval, 'expectedInterval');
    }
    final errors = <String>[];
    final warnings = <String>[];
    if (candles.length < minimumCandles) errors.add('عدد الشموع أقل من الحد الأدنى');
    for (var i = 0; i < candles.length; i++) {
      final c = candles[i];
      if (![c.open, c.high, c.low, c.close, c.volume].every((v) => v.isFinite)) {
        errors.add('قيمة غير رقمية في الشمعة $i');
        continue;
      }
      if (c.open <= 0 || c.high <= 0 || c.low <= 0 || c.close <= 0 || c.volume < 0) {
        errors.add('قيمة سعر أو حجم غير صالحة في الشمعة $i');
      }
      if (c.high < c.low || c.high < c.open || c.high < c.close ||
          c.low > c.open || c.low > c.close) {
        errors.add('تركيب OHLC غير متسق في الشمعة $i');
      }
      if (i > 0) {
        final delta = c.openTime.difference(candles[i - 1].openTime);
        if (delta <= Duration.zero) errors.add('الشموع ليست مرتبة زمنيًا أو مكررة');
        if (expectedInterval != null && delta.inMicroseconds > expectedInterval.inMicroseconds * 2) {
          warnings.add('فجوة زمنية بين الشمعتين ${i - 1} و$i');
        }
      }
    }
    final uniqueErrors = errors.toSet().toList(growable: false);
    final score = (100 - uniqueErrors.length * 20 - warnings.length * 5)
        .clamp(0, 100).toInt();
    return DataQualityReport(valid: uniqueErrors.isEmpty, score: score,
      errors: List.unmodifiable(uniqueErrors),
      warnings: List.unmodifiable(warnings), candleCount: candles.length);
  }
}
