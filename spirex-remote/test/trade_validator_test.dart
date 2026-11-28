import 'package:flutter_test/flutter_test.dart';
import 'package:spirex_analyzer/core/analysis/trade_validator.dart';

Map<String, dynamic> _buyPlan({
  double entryLow = 99.5,
  double entryHigh = 100.5,
  double stop = 98.4,
  double tp1 = 103.2,
  double? tp2 = 104.8,
}) =>
    <String, dynamic>{
      'decision': 'BUY',
      'entryLow': entryLow,
      'entryHigh': entryHigh,
      'stopLoss': stop,
      'target1': tp1,
      'target2': tp2,
      'waitReason': null,
    };

void main() {
  test('consistent BUY plan passes and exposes computed R:R', () {
    final result = TradeValidator.validate(
      plan: _buyPlan(),
      price: 100,
      atr: 1.0,
      riskPreset: '1%',
    );
    expect(result.valid, isTrue);
    expect(result.decision, 'BUY');
    expect(result.computedRr, closeTo(2.0, 0.01));
  });

  test('stop on the wrong side downgrades the plan to WAIT', () {
    final result = TradeValidator.validate(
      plan: _buyPlan(stop: 101),
      price: 100,
      atr: 1.0,
    );
    expect(result.valid, isFalse);
    expect(result.decision, 'WAIT');
    expect(result.violations, isNotEmpty);
    expect(result.plan['waitReason'], isNotEmpty);
  });

  test('R:R below 1:2 is rejected', () {
    final result = TradeValidator.validate(
      plan: _buyPlan(tp1: 101.6),
      price: 100,
      atr: 1.0,
    );
    expect(result.valid, isFalse);
    expect(result.decision, 'WAIT');
  });

  test('entry far from price is rejected', () {
    final result = TradeValidator.validate(
      plan: _buyPlan(entryLow: 119.5, entryHigh: 120.5, stop: 118, tp1: 125),
      price: 100,
      atr: 1.0,
    );
    expect(result.valid, isFalse);
    expect(result.violations.any((v) => v.contains('بعيدة')), isTrue);
  });

  test('WAIT plan without a reason is flagged', () {
    final result = TradeValidator.validate(
      plan: <String, dynamic>{'decision': 'WAIT', 'waitReason': ''},
      price: 100,
      atr: 1.0,
    );
    expect(result.decision, 'WAIT');
    expect(result.violations, isNotEmpty);
  });

  test('expert preset caps the stop at 0.5 percent', () {
    final result = TradeValidator.validate(
      plan: _buyPlan(stop: 98.4),
      price: 100,
      atr: 1.0,
      riskPreset: '0.5%',
    );
    expect(result.valid, isFalse);
  });

  test('non-finite prices and ATR cannot produce a tradable plan', () {
    for (final invalidPrice in [double.nan, double.infinity]) {
      final result = TradeValidator.validate(
        plan: _buyPlan(),
        price: invalidPrice,
        atr: 1,
      );
      expect(result.decision, 'WAIT');
      expect(result.valid, isFalse);
    }
    for (final invalidAtr in [double.nan, double.infinity, -1.0]) {
      final result = TradeValidator.validate(
        plan: _buyPlan(),
        price: 100,
        atr: invalidAtr,
      );
      expect(result.decision, 'WAIT');
      expect(result.valid, isFalse);
    }
  });

  test('reversed entry bands are rejected', () {
    final result = TradeValidator.validate(
      plan: _buyPlan(entryLow: 101, entryHigh: 99),
      price: 100,
      atr: 1,
    );
    expect(result.valid, isFalse);
    expect(result.violations.any((violation) => violation.contains('معكوس')), isTrue);
  });
}
