import '../models.dart';

class BacktestSignal {
  const BacktestSignal({required this.direction, required this.entry,
    required this.stop, required this.target, required this.signalTime});
  final String direction; // BUY or SELL
  final double entry, stop, target;
  final DateTime signalTime;
}

class BacktestTrade {
  const BacktestTrade({required this.signal, required this.exitPrice,
    required this.exitTime, required this.rMultiple, required this.outcome});
  final BacktestSignal signal;
  final double exitPrice, rMultiple;
  final DateTime exitTime;
  final String outcome;
}

class BacktestReport {
  const BacktestReport({required this.trades, required this.winRate,
    required this.profitFactor, required this.expectancyR,
    required this.maxDrawdownR, required this.netR});
  final List<BacktestTrade> trades;
  final double winRate, expectancyR, maxDrawdownR, netR;
  final double? profitFactor;
}

/// Simple, conservative OHLC backtester for pre-generated signals.
/// If stop and target are both touched in one candle, stop is assumed first.
class BacktestEngine {
  const BacktestEngine();

  BacktestReport run({required List<Candle> candles,
    required List<BacktestSignal> signals, double feeR = 0.0,
    double slippageR = 0.0}) {
    if (!feeR.isFinite || feeR < 0 || !slippageR.isFinite || slippageR < 0) {
      throw ArgumentError('Fees and slippage must be finite non-negative R values');
    }
    final ordered = [...signals]..sort((a, b) => a.signalTime.compareTo(b.signalTime));
    final orderedCandles = [...candles]..sort((a, b) => a.openTime.compareTo(b.openTime));
    final trades = <BacktestTrade>[];
    for (final signal in ordered) {
      if (signal.entry <= 0 || signal.stop <= 0 || signal.target <= 0) continue;
      final isBuy = signal.direction.toUpperCase() == 'BUY';
      if (!isBuy && signal.direction.toUpperCase() != 'SELL') continue;
      final risk = (signal.entry - signal.stop).abs();
      if (risk == 0 || (isBuy && !(signal.stop < signal.entry && signal.target > signal.entry)) ||
          (!isBuy && !(signal.stop > signal.entry && signal.target < signal.entry))) continue;
      final future = orderedCandles.where((c) => c.openTime.isAfter(signal.signalTime)).toList();
      var entered = false;
      for (final candle in future) {
        if (!entered) {
          // Signals are modeled as limit entries; do not count a trade until
          // the candle range actually reaches the planned entry price.
          entered = candle.low <= signal.entry && candle.high >= signal.entry;
          if (!entered) continue;
        }
        final stopHit = isBuy ? candle.low <= signal.stop : candle.high >= signal.stop;
        final targetHit = isBuy ? candle.high >= signal.target : candle.low <= signal.target;
        if (!stopHit && !targetHit) continue;
        final exit = stopHit ? signal.stop : signal.target;
        final grossR = (isBuy ? exit - signal.entry : signal.entry - exit) / risk;
        final netR = grossR - feeR - slippageR;
        trades.add(BacktestTrade(signal: signal, exitPrice: exit,
          exitTime: candle.openTime, rMultiple: netR,
          outcome: netR > 0 ? 'WIN' : netR < 0 ? 'LOSS' : 'BREAKEVEN'));
        break;
      }
    }
    final wins = trades.where((t) => t.rMultiple > 0).length;
    final grossWin = trades.where((t) => t.rMultiple > 0).fold<double>(0, (s, t) => s + t.rMultiple);
    final grossLoss = trades.where((t) => t.rMultiple < 0).fold<double>(0, (s, t) => s + t.rMultiple.abs());
    var equity = 0.0, peak = 0.0, maxDd = 0.0;
    for (final trade in trades) {
      equity += trade.rMultiple;
      if (equity > peak) peak = equity;
      if (peak - equity > maxDd) maxDd = peak - equity;
    }
    return BacktestReport(trades: List.unmodifiable(trades),
      winRate: trades.isEmpty ? 0 : wins / trades.length,
      profitFactor: grossLoss == 0 ? null : grossWin / grossLoss,
      expectancyR: trades.isEmpty ? 0 : trades.fold<double>(0, (s, t) => s + t.rMultiple) / trades.length,
      maxDrawdownR: maxDd, netR: equity);
  }
}
