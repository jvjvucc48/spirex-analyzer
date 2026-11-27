import 'package:flutter_test/flutter_test.dart';
import 'package:spirex_analyzer/models.dart';
import 'package:spirex_analyzer/services/ta_service.dart';

void main() {
  const ta = TaService();

  test('EMA returns null for insufficient input and a finite latest value', () {
    expect(ta.ema([1, 2], 3), isNull);
    expect(ta.ema([1, 2, 3], 3), closeTo(2.25, 1e-9));
  });

  test('RSI handles a flat market without division by zero', () {
    expect(ta.rsi(List<double>.filled(20, 100), 14), 50);
  });

  test('ATR computes from chronological OHLC candles', () {
    final candles = List.generate(
        4,
        (i) => Candle(
              openTime: DateTime.utc(2025, 1, 1).add(Duration(hours: i)),
              open: 10.0 + i,
              high: 12.0 + i,
              low: 9.0 + i,
              close: 11.0 + i,
              volume: 1.0,
            ));
    expect(ta.atr(candles, period: 3), closeTo(3, 1e-9));
  });
}
