import 'package:flutter_test/flutter_test.dart';
import 'package:spirex_analyzer/core/analysis/data_quality.dart';
import 'package:spirex_analyzer/models.dart';

List<Candle> _series({int count = 80, DateTime? last, double volume = 1000}) {
  final end = last ?? DateTime.now().toUtc();
  return List<Candle>.generate(count, (i) {
    final offset = Duration(hours: i - (count - 1));
    final base = 100 + i.toDouble();
    return Candle(
      openTime: end.add(offset),
      open: base,
      high: base + 1,
      low: base - 1,
      close: base + 0.5,
      volume: volume,
    );
  });
}

void main() {
  test('clean, fresh series passes the quality gate', () {
    final report = DataQualityChecker.check(
      candles: _series(),
      timeframe: '1h',
      price: 179.5,
    );
    expect(report.valid, isTrue, reason: report.issues.join(', '));
    expect(report.score, greaterThan(90));
  });

  test('duplicate timestamps invalidate the feed', () {
    final candles = _series();
    final broken = <Candle>[
      ...candles.sublist(0, 10),
      Candle(
        openTime: candles[9].openTime,
        open: 1,
        high: 2,
        low: 0.5,
        close: 1.5,
        volume: 10,
      ),
      ...candles.sublist(10),
    ];
    final report = DataQualityChecker.check(
      candles: broken,
      timeframe: '1h',
      price: 179.5,
    );
    expect(report.valid, isFalse);
    expect(report.issues.any((issue) => issue.contains('ترتيب')), isTrue);
  });

  test('inconsistent OHLC invalidates the feed', () {
    final candles = _series();
    candles[5] = Candle(
      openTime: candles[5].openTime,
      open: 10,
      high: 5,
      low: 11,
      close: 9,
      volume: 1,
    );
    final report = DataQualityChecker.check(
      candles: candles,
      timeframe: '1h',
      price: 179.5,
    );
    expect(report.valid, isFalse);
    expect(report.issues.any((issue) => issue.contains('OHLC')), isTrue);
  });

  test('stale candles invalidate the feed', () {
    final report = DataQualityChecker.check(
      candles: _series(last: DateTime.now().toUtc().subtract(const Duration(days: 3))),
      timeframe: '1h',
      price: 179.5,
    );
    expect(report.valid, isFalse);
    expect(report.issues.any((issue) => issue.contains('حديثة')), isTrue);
  });

  test('future-dated candles invalidate the feed', () {
    final future = DateTime.now().toUtc().add(const Duration(hours: 1));
    final report = DataQualityChecker.check(
      candles: _series(last: future),
      timeframe: '1h',
      price: 179.5,
    );
    expect(report.valid, isFalse);
    expect(report.issues.any((issue) => issue.contains('مستقبلية')), isTrue);
  });

  test('zero volume is permitted when the data source has no volume feed', () {
    final report = DataQualityChecker.check(
      candles: _series(volume: 0),
      timeframe: '1h',
      price: 179.5,
      requireVolume: false,
    );
    expect(report.valid, isTrue, reason: report.issues.join(', '));
    expect(report.hasVolume, isFalse);
  });

  test('empty feed is invalid', () {
    final report = DataQualityChecker.check(
      candles: const <Candle>[],
      timeframe: '1h',
      price: 100,
    );
    expect(report.valid, isFalse);
    expect(report.score, 0);
  });
}
