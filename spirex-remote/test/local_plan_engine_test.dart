import 'package:flutter_test/flutter_test.dart';
import 'package:spirex_analyzer/engines/analysis/local_plan_engine.dart';
import 'package:spirex_analyzer/engines/multi_timeframe/mtf_engine.dart';
import 'package:spirex_analyzer/models.dart';

MarketSnapshot _snapshot({String symbol = 'BTCUSDT', double volume = 100}) {
  final now = DateTime.now().toUtc();
  final candles = List<Candle>.generate(30, (index) {
    final close = 100 + index * 0.001;
    return Candle(
      openTime: now.subtract(Duration(hours: 30 - index)),
      open: close - 0.01,
      high: close + 0.05,
      low: close - 0.05,
      close: close,
      volume: volume,
    );
  });
  return MarketSnapshot(
    symbol: symbol,
    timeframe: '1h',
    generatedAt: now,
    price: 100,
    atr: 0.1,
    rsi: 55,
    macd: const <String, double?>{'histogram': 0.2},
    pivotLevels: const <double>[99.8],
    trend: 'UP',
    candles: candles,
  );
}

void main() {
  const engine = LocalPlanEngine();
  const aligned = <MtfFrame>[
    MtfFrame(timeframe: '1h', trend: 'UP'),
    MtfFrame(timeframe: '4h', trend: 'UP'),
    MtfFrame(timeframe: '1d', trend: 'UP'),
  ];

  test('aligned local evidence creates a bounded plan without cloud access', () {
    final result = engine.analyze(
      snapshot: _snapshot(),
      frames: aligned,
      riskPreset: '1%',
      proMode: true,
    );
    expect(result['localEngine'], isTrue);
    expect(result['decision'], 'BUY');
    expect(result['entryLow'], lessThan(result['entryHigh'] as num));
    expect(result['stopLoss'], lessThan(result['entry'] as num));
    expect(result['target1'], greaterThan(result['entry'] as num));
    expect(result['target2'], greaterThan(result['target1'] as num));
  });

  test('pro mode waits unless all three decision frames agree', () {
    final result = engine.analyze(
      snapshot: _snapshot(),
      frames: aligned.take(2).toList(),
      riskPreset: '1%',
      proMode: true,
    );
    expect(result['decision'], 'WAIT');
    expect(result['entry'], isNull);
  });

  test('forex may use price and trend evidence when volume is unavailable', () {
    final result = engine.analyze(
      snapshot: _snapshot(symbol: 'EURUSD=X', volume: 0),
      frames: aligned,
      riskPreset: '1%',
      proMode: false,
    );
    expect(result['decision'], 'BUY');
    expect(result['rationale'], contains('لا يوفر حجماً موثوقاً'));
  });
}
