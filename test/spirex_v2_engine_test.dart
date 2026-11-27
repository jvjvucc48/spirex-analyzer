import 'package:flutter_test/flutter_test.dart';
import 'package:spirex_analyzer/models.dart';
import 'package:spirex_analyzer/services/backtest_engine.dart';
import 'package:spirex_analyzer/services/data_quality_service.dart';
import 'package:spirex_analyzer/services/paper_trading_service.dart';
import 'package:spirex_analyzer/services/market_structure_service.dart';
import 'package:spirex_analyzer/services/market_regime_service.dart';
import 'package:spirex_analyzer/services/volume_profile_service.dart';
import 'package:spirex_analyzer/services/trade_validator.dart';

Candle candle(int hour, {double open = 100, double high = 103,
  double low = 98, double close = 101}) => Candle(
  openTime: DateTime.utc(2026, 1, 1).add(Duration(hours: hour)),
  open: open, high: high, low: low, close: close, volume: 10);

void main() {
  test('validator accepts a correctly ordered BUY and computes R multiple', () {
    final result = const TradeValidator().validate({
      'decision': 'BUY', 'entry': 100.0, 'stopLoss': 98.0,
      'target1': 104.0, 'target2': 106.0,
    }, marketPrice: 100);
    expect(result.valid, isTrue);
    expect(result.riskReward, 2.0);
  });

  test('validator rejects inverted BUY stop and target', () {
    final result = const TradeValidator().validate({
      'decision': 'BUY', 'entry': 100.0, 'stopLoss': 102.0,
      'target1': 104.0, 'target2': 106.0,
    });
    expect(result.valid, isFalse);
  });

  test('data quality detects malformed OHLC and duplicate time', () {
    final report = const DataQualityService().validate([
      candle(0), candle(0, high: 90, low: 95),
    ], minimumCandles: 2);
    expect(report.valid, isFalse);
    expect(report.errors, isNotEmpty);
  });

  test('backtest assumes stop first when stop and target touch same candle', () {
    final signal = BacktestSignal(direction: 'BUY', entry: 100, stop: 98,
      target: 104, signalTime: DateTime.utc(2026, 1, 1));
    final report = const BacktestEngine().run(
      candles: [candle(1, high: 105, low: 97)], signals: [signal]);
    expect(report.trades, hasLength(1));
    expect(report.trades.first.outcome, 'LOSS');
    expect(report.netR, -1);
  });

  test('market structure emits no false events for insufficient candles', () {
    expect(const MarketStructureService().analyze([candle(0), candle(1)]), isEmpty);
  });

  test('volume profile computes POC from candle volume bins', () {
    final result = const VolumeProfileService().calculate([
      candle(0, open: 100, high: 102, low: 98, close: 100),
      candle(1, open: 110, high: 112, low: 108, close: 110),
    ], bins: 8);
    expect(result.totalVolume, 20);
    expect(result.pointOfControl, isNotNull);
    expect(result.valueAreaLow, lessThanOrEqualTo(result.valueAreaHigh!));
  });

  test('market regime reports unknown when history is insufficient', () {
    final result = const MarketRegimeService().classify(
        List.generate(20, (i) => candle(i)));
    expect(result.regime, 'UNKNOWN');
  });

  test('paper trade closes conservatively when both levels hit', () {
    const service = PaperTradingService();
    final pending = service.open(id: 'x', direction: 'BUY', entry: 100,
      stop: 98, target: 104);
    final closed = service.update(pending, candle(1, high: 105, low: 97));
    expect(closed.status, 'CLOSED');
    expect(closed.resultR, -1);
  });
}
