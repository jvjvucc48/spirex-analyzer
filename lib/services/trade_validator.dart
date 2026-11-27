/// Deterministic validation for AI-proposed trade plans.
/// A language model is never trusted to validate its own prices or R:R.
class TradeValidationResult {
  const TradeValidationResult({required this.valid, required this.errors,
    this.riskReward, this.entry});
  final bool valid;
  final List<String> errors;
  final double? riskReward;
  final double? entry;
}

class TradeValidator {
  const TradeValidator();

  TradeValidationResult validate(Map<String, dynamic> plan,
      {double? marketPrice, double maxStopDistancePct = 2.0}) {
    if (!maxStopDistancePct.isFinite || maxStopDistancePct <= 0) {
      throw ArgumentError.value(maxStopDistancePct, 'maxStopDistancePct');
    }
    final decision = plan['decision']?.toString().toUpperCase();
    if (decision == 'WAIT') {
      return const TradeValidationResult(valid: true, errors: []);
    }
    final errors = <String>[];
    if (decision != 'BUY' && decision != 'SELL') {
      errors.add('قرار التداول غير معروف');
    }
    final entryLow = _number(plan['entryLow']);
    final entryHigh = _number(plan['entryHigh']);
    if (entryLow != null && entryHigh != null && entryLow > entryHigh) {
      errors.add('نطاق الدخول معكوس');
    }
    final entry = _number(plan['entry']) ?? _midpoint(entryLow, entryHigh);
    final stop = _number(plan['stopLoss']);
    final target1 = _number(plan['target1']);
    final target2 = _number(plan['target2']);
    if (entry == null || entry <= 0) errors.add('سعر الدخول مفقود أو غير صالح');
    if (stop == null || stop <= 0) errors.add('وقف الخسارة مفقود أو غير صالح');
    if (target1 == null || target1 <= 0) errors.add('الهدف الأول مفقود أو غير صالح');
    if (target2 == null || target2 <= 0) errors.add('الهدف الثاني مفقود أو غير صالح');
    if (errors.isNotEmpty) return TradeValidationResult(valid: false, errors: errors);

    if (entry == null || stop == null || target1 == null || target2 == null) {
      return TradeValidationResult(valid: false, errors: errors);
    }
    final risk = (entry - stop).abs();
    if (risk <= 0) errors.add('المسافة بين الدخول والوقف تساوي صفرًا');
    final reward = (target1 - entry).abs();
    final rr = risk > 0 ? reward / risk : null;
    if (decision == 'BUY') {
      if (!(stop < entry && target1 > entry && target2 > target1)) {
        errors.add('ترتيب أسعار الشراء غير صحيح');
      }
    } else if (!(stop > entry && target1 < entry && target2 < target1)) {
      errors.add('ترتيب أسعار البيع غير صحيح');
    }
    if (rr != null && rr < 2.0) errors.add('العائد إلى المخاطرة أقل من الحد الأدنى 1:2');
    if (marketPrice != null && (!marketPrice.isFinite || marketPrice <= 0)) {
      errors.add('السعر الحالي غير صالح');
    }
    if (risk > 0 && entry > 0 && risk / entry * 100 > maxStopDistancePct) {
      errors.add('مسافة وقف الخسارة تتجاوز الحد المسموح');
    }
    return TradeValidationResult(valid: errors.isEmpty,
        errors: List.unmodifiable(errors), riskReward: rr, entry: entry);
  }

  double? _number(Object? value) {
    if (value is num && value.isFinite) return value.toDouble();
    if (value == null) return null;
    final parsed = double.tryParse(value.toString());
    return parsed != null && parsed.isFinite ? parsed : null;
  }

  double? _midpoint(double? a, double? b) =>
      a == null ? b : b == null ? a : (a + b) / 2;
}
