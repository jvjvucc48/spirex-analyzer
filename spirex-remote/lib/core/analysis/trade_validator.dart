/// Numeric gatekeeper: a plan is only displayed as BUY/SELL if its levels pass
/// arithmetic checks. Otherwise it is downgraded to WAIT with explicit reasons.
class TradeValidation {
  const TradeValidation({
    required this.valid,
    required this.decision,
    required this.violations,
    required this.plan,
    this.computedRr,
    this.stopPercent,
    this.entryDistancePercent,
  });

  final bool valid;
  final String decision; // BUY | SELL | WAIT after validation
  final List<String> violations;
  final Map<String, dynamic> plan;
  final double? computedRr;
  final double? stopPercent;
  final double? entryDistancePercent;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'valid': valid,
        'decision': decision,
        'computedRr': computedRr,
        'stopPercent': stopPercent,
        'entryDistancePercent': entryDistancePercent,
        'violations': violations,
      };
}

class TradeValidator {
  TradeValidator._();

  /// Hard ceiling for the stop distance, per the extracted rule book:
  /// 2% of entry for the standard engine, 0.5% for the expert preset.
  static double maxStopPercent(String riskPreset) =>
      riskPreset.startsWith('0.5') ? 0.5 : 2.0;

  static TradeValidation validate({
    required Map<String, dynamic> plan,
    required double price,
    required double? atr,
    String riskPreset = '1%',
    bool expertMode = false,
  }) {
    final decision = (plan['decision']?.toString() ?? 'WAIT').toUpperCase();
    final violations = <String>[];
    final sanitized = Map<String, dynamic>.from(plan);

    if (decision == 'WAIT') {
      final reason = plan['waitReason']?.toString().trim() ?? '';
      return TradeValidation(
        valid: true,
        decision: 'WAIT',
        violations: reason.isEmpty ? const ['سبب الانتظار غير مذكور'] : const [],
        plan: sanitized,
        entryDistancePercent: null,
      );
    }
    if (decision != 'BUY' && decision != 'SELL') {
      return _downgrade(
        plan: sanitized,
        violations: ['قرار غير معروف: $decision'],
      );
    }

    if (!price.isFinite || price <= 0) {
      return _downgrade(
        plan: sanitized,
        violations: ['السعر الحالي غير صالح؛ لا يمكن التحقق من الخطة'],
      );
    }
    if (atr != null && (!atr.isFinite || atr < 0)) {
      return _downgrade(
        plan: sanitized,
        violations: ['قيمة ATR غير صالحة؛ لا يمكن التحقق من المخاطرة'],
      );
    }

    final isBuy = decision == 'BUY';
    final entryLow = _num(plan['entryLow']);
    final entryHigh = _num(plan['entryHigh'] ?? plan['entryLow']);
    final stop = _num(plan['stopLoss']);
    final tp1 = _num(plan['target1']);
    final tp2 = _num(plan['target2']);

    if (plan['entryHigh'] != null && entryHigh == null) {
      violations.add('الحد الأعلى للدخول غير صالح');
    }
    if (entryLow != null && entryHigh != null && entryHigh < entryLow) {
      violations.add('نطاق الدخول معكوس');
    }
    if (plan['target2'] != null && tp2 == null) {
      violations.add('الهدف الثاني غير صالح');
    }
    if (entryLow == null || entryLow <= 0) {
      violations.add('سعر الدخول غير مذكور أو غير صالح');
    }
    if (stop == null || stop <= 0) {
      violations.add('وقف الخسارة غير مذكور أو غير صالح');
    }
    if (tp1 == null || tp1 <= 0) {
      violations.add('الهدف الأول غير مذكور أو غير صالح');
    }
    if (violations.isNotEmpty) {
      return _downgrade(plan: sanitized, violations: violations);
    }

    final entryMid = entryHigh != null && entryHigh > entryLow!
        ? (entryLow + entryHigh) / 2
        : entryLow!;
    final stopValue = stop!;
    final tp1Value = tp1!;

    // Direction consistency: stop on the invalidation side, targets beyond.
    if (isBuy) {
      if (stopValue >= entryLow) {
        violations.add('وقف الشراء يجب أن يكون تحت منطقة الدخول');
      }
      if (tp1Value <= entryMid) {
        violations.add('هدف الشراء يجب أن يكون فوق الدخول');
      }
      if (tp2 != null && tp2 <= tp1Value) {
        violations.add('الهدف الثاني يجب أن يتجاوز الأول');
      }
    } else {
      if (stopValue <= entryMid) {
        violations.add('وقف البيع يجب أن يكون فوق منطقة الدخول');
      }
      if (tp1Value >= entryMid) {
        violations.add('هدف البيع يجب أن يكون تحت الدخول');
      }
      if (tp2 != null && tp2 >= tp1Value) {
        violations.add('الهدف الثاني يجب أن يتجاوز الأول');
      }
    }

    final entryDistance = (entryMid - price).abs() / price * 100;
    final atrDistance = atr == null ? 0.0 : atr * 4;
    final maxEntryDistance = (atrDistance / price * 100).clamp(1.0, 3.0);
    if (entryDistance > maxEntryDistance) {
      violations.add(
          'منطقة الدخول بعيدة عن السعر الحالي (${entryDistance.toStringAsFixed(2)}%)');
    }

    final riskDistance = (entryMid - stopValue).abs();
    final stopPercent = riskDistance / entryMid * 100;
    final minStopPercent = atr == null ? 0.5 : atr * 1.5 / entryMid * 100;
    final effectiveMin = minStopPercent.clamp(0.5, 2.0);
    // Expert preset caps the stop at 0.5% regardless of the risk label.
    final ceiling = expertMode ? 0.5 : maxStopPercent(riskPreset);

    if (stopPercent < effectiveMin && stopPercent < 0.5) {
      violations.add(
          'وقف قريب جداً (${stopPercent.toStringAsFixed(2)}% < ${effectiveMin.toStringAsFixed(2)}%)');
    }
    if (stopPercent > ceiling) {
      violations.add(
          'وقف أبعد من سقف المخاطرة (${stopPercent.toStringAsFixed(2)}% > ${ceiling.toStringAsFixed(1)}%)');
    }

    final rr = riskDistance == 0
        ? null
        : (tp1Value - entryMid).abs() / riskDistance;
    if (rr != null && rr < 1.9) {
      violations.add('نسبة العائد إلى المخاطرة ${rr.toStringAsFixed(2)} أقل من 1:2');
    }

    if (violations.isNotEmpty) {
      final downgraded = _downgrade(plan: sanitized, violations: violations);
      return TradeValidation(
        valid: false,
        decision: 'WAIT',
        violations: downgraded.violations,
        plan: downgraded.plan,
        computedRr: rr,
        stopPercent: stopPercent,
        entryDistancePercent: entryDistance,
      );
    }

    sanitized['rrComputed'] = rr == null ? null : double.parse(rr.toStringAsFixed(2));
    return TradeValidation(
      valid: true,
      decision: decision,
      violations: const [],
      plan: sanitized,
      computedRr: rr,
      stopPercent: stopPercent,
      entryDistancePercent: entryDistance,
    );
  }

  static TradeValidation _downgrade({
    required Map<String, dynamic> plan,
    required List<String> violations,
  }) {
    final sanitized = Map<String, dynamic>.from(plan)
      ..['decision'] = 'WAIT'
      ..['waitReason'] = violations.join(' · ');
    return TradeValidation(
      valid: false,
      decision: 'WAIT',
      violations: violations,
      plan: sanitized,
    );
  }

  static double? _num(Object? value) {
    if (value is num) {
      final result = value.toDouble();
      return result.isFinite && result > 0 ? result : null;
    }
    final parsed = double.tryParse(value?.toString() ?? '');
    return parsed == null || !parsed.isFinite || parsed <= 0 ? null : parsed;
  }
}
