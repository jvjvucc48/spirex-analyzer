import '../models.dart';

/// Pure-Dart technical-analysis calculations. Inputs are expected in chronological
/// order (oldest first); methods return null when there is insufficient history.
class TaService {
  const TaService();

  List<double?> emaSeries(List<double> values, int period) {
    _validatePeriod(period);
    final output = List<double?>.filled(values.length, null);
    if (values.length < period) return output;
    // Standard EMA initialization: seed with the first-period SMA.
    var current = 0.0;
    for (var i = 0; i < period; i++) {
      current += values[i];
    }
    current /= period;
    output[period - 1] = current;
    final alpha = 2 / (period + 1);
    for (var i = period; i < values.length; i++) {
      current = (values[i] * alpha) + (current * (1 - alpha));
      output[i] = current;
    }
    return output;
  }

  double? ema(List<double> values, int period) {
    final series = emaSeries(values, period);
    return series.isEmpty ? null : series.last;
  }

  /// Wilder's smoothed RSI, seeded by the arithmetic mean of the first period
  /// gains/losses. A flat series returns 50; no losses with gains returns 100.
  double? rsi(List<double> closes, int period) {
    _validatePeriod(period);
    if (closes.length <= period) return null;
    var gain = 0.0;
    var loss = 0.0;
    for (var i = 1; i <= period; i++) {
      final change = closes[i] - closes[i - 1];
      if (change > 0) {
        gain += change;
      } else {
        loss -= change;
      }
    }
    var averageGain = gain / period;
    var averageLoss = loss / period;
    for (var i = period + 1; i < closes.length; i++) {
      final change = closes[i] - closes[i - 1];
      averageGain =
          ((averageGain * (period - 1)) + (change > 0 ? change : 0)) / period;
      averageLoss =
          ((averageLoss * (period - 1)) + (change < 0 ? -change : 0)) / period;
    }
    if (averageGain == 0 && averageLoss == 0) return 50;
    if (averageLoss == 0) return 100;
    if (averageGain == 0) return 0;
    final relativeStrength = averageGain / averageLoss;
    return 100 - (100 / (1 + relativeStrength));
  }

  /// MACD line, signal line and histogram, each aligned to the end of [closes].
  Map<String, double?> macd(
    List<double> closes, {
    int fastPeriod = 12,
    int slowPeriod = 26,
    int signalPeriod = 9,
  }) {
    _validatePeriod(fastPeriod);
    _validatePeriod(slowPeriod);
    _validatePeriod(signalPeriod);
    if (fastPeriod >= slowPeriod) {
      throw ArgumentError('fastPeriod must be less than slowPeriod');
    }
    final empty = <String, double?>{
      'macd': null,
      'signal': null,
      'histogram': null
    };
    if (closes.length < slowPeriod) return empty;
    final fast = emaSeries(closes, fastPeriod);
    final slow = emaSeries(closes, slowPeriod);
    final line = List<double?>.generate(closes.length, (i) {
      if (fast[i] == null || slow[i] == null) return null;
      return fast[i]! - slow[i]!;
    });
    final validLine =
        line.skip(slowPeriod - 1).whereType<double>().toList(growable: false);
    final signalOnValid = emaSeries(validLine, signalPeriod);
    final signal = signalOnValid.isEmpty ? null : signalOnValid.last;
    final macdValue = line.last;
    if (macdValue == null || signal == null) return empty;
    return <String, double?>{
      'macd': macdValue,
      'signal': signal,
      'histogram': macdValue - signal,
    };
  }

  Map<String, double?> bollingerBands(List<double> values,
      {int period = 20, double deviations = 2}) {
    _validatePeriod(period);
    if (!deviations.isFinite || deviations <= 0) {
      throw ArgumentError.value(deviations, 'deviations');
    }
    if (values.length < period) {
      return <String, double?>{'middle': null, 'upper': null, 'lower': null};
    }
    final window = values.sublist(values.length - period);
    final mean = window.reduce((a, b) => a + b) / period;
    final variance = window
            .map((value) => (value - mean) * (value - mean))
            .reduce((a, b) => a + b) /
        period;
    final width = deviations * _sqrt(variance);
    return <String, double?>{
      'middle': mean,
      'upper': mean + width,
      'lower': mean - width
    };
  }

  /// Average Directional Index using Wilder smoothing.
  double? adx(List<Candle> candles, {int period = 14}) {
    _validatePeriod(period);
    if (candles.length < period * 2 + 1) return null;
    final tr = <double>[];
    final plus = <double>[];
    final minus = <double>[];
    for (var i = 1; i < candles.length; i++) {
      final current = candles[i], previous = candles[i - 1];
      tr.add(_max3(current.high - current.low,
          (current.high - previous.close).abs(),
          (current.low - previous.close).abs()));
      final up = current.high - previous.high;
      final down = previous.low - current.low;
      plus.add(up > down && up > 0 ? up : 0);
      minus.add(down > up && down > 0 ? down : 0);
    }
    var smoothTr = tr.take(period).fold<double>(0, (a, b) => a + b);
    var smoothPlus = plus.take(period).fold<double>(0, (a, b) => a + b);
    var smoothMinus = minus.take(period).fold<double>(0, (a, b) => a + b);
    final dx = <double>[];
    for (var i = period; i < tr.length; i++) {
      smoothTr = smoothTr - smoothTr / period + tr[i];
      smoothPlus = smoothPlus - smoothPlus / period + plus[i];
      smoothMinus = smoothMinus - smoothMinus / period + minus[i];
      if (smoothTr <= 0) continue;
      final plusDi = 100 * smoothPlus / smoothTr;
      final minusDi = 100 * smoothMinus / smoothTr;
      final denominator = plusDi + minusDi;
      dx.add(denominator == 0 ? 0 : 100 * (plusDi - minusDi).abs() / denominator);
    }
    if (dx.length < period) return null;
    var value = dx.take(period).fold<double>(0, (a, b) => a + b) / period;
    for (var i = period; i < dx.length; i++) {
      value = ((value * (period - 1)) + dx[i]) / period;
    }
    return value;
  }

  /// Session VWAP for the UTC date of the latest candle. Returns null when
  /// volume is unavailable (common for some FX quote feeds).
  double? vwap(List<Candle> candles) {
    if (candles.isEmpty) return null;
    final latest = candles.last.openTime.toUtc();
    var weighted = 0.0, totalVolume = 0.0;
    for (final candle in candles) {
      final time = candle.openTime.toUtc();
      if (time.year != latest.year || time.month != latest.month || time.day != latest.day) continue;
      final typical = (candle.high + candle.low + candle.close) / 3;
      weighted += typical * candle.volume;
      totalVolume += candle.volume;
    }
    return totalVolume <= 0 ? null : weighted / totalVolume;
  }

  double? volumeSma(List<Candle> candles, {int period = 20}) {
    _validatePeriod(period);
    if (candles.length < period) return null;
    final values = candles.skip(candles.length - period).map((c) => c.volume).toList();
    if (values.any((v) => !v.isFinite || v < 0)) return null;
    return values.reduce((a, b) => a + b) / period;
  }

  /// Stochastic RSI on a 0–100 scale.
  double? stochasticRsi(List<double> closes, {int rsiPeriod = 14, int stochPeriod = 14}) {
    _validatePeriod(rsiPeriod);
    _validatePeriod(stochPeriod);
    if (closes.length < rsiPeriod + stochPeriod) return null;
    final values = <double>[];
    for (var end = rsiPeriod + 1; end <= closes.length; end++) {
      final value = rsi(closes.sublist(0, end), rsiPeriod);
      if (value != null) values.add(value);
    }
    if (values.length < stochPeriod) return null;
    final window = values.sublist(values.length - stochPeriod);
    final low = window.reduce((a, b) => a < b ? a : b);
    final high = window.reduce((a, b) => a > b ? a : b);
    return high == low ? 50 : (window.last - low) / (high - low) * 100;
  }

  /// Simple mean of the latest [period] true ranges.
  double? atr(List<Candle> candles, {int period = 14}) {
    _validatePeriod(period);
    if (candles.length <= period) return null;
    final ranges = <double>[];
    for (var i = 1; i < candles.length; i++) {
      final candle = candles[i];
      final previousClose = candles[i - 1].close;
      ranges.add(_max3(
        candle.high - candle.low,
        (candle.high - previousClose).abs(),
        (candle.low - previousClose).abs(),
      ));
    }
    return ranges.skip(ranges.length - period).reduce((a, b) => a + b) / period;
  }

  /// Detects local swing highs/lows and groups nearby prices. Pivot candidates
  /// require [leftBars] and [rightBars] strictly lower/higher neighboring bars.
  List<double> pivotLevels(
    List<Candle> candles, {
    int leftBars = 3,
    int rightBars = 3,
    double clusterTolerance = 0.007,
    int? maxLevels,
  }) {
    if (leftBars < 1 || rightBars < 1) {
      throw ArgumentError('Pivot widths must be positive');
    }
    if (maxLevels != null && maxLevels < 1) {
      throw ArgumentError.value(maxLevels, 'maxLevels');
    }
    final candidates = <double>[];
    for (var i = leftBars; i < candles.length - rightBars; i++) {
      final candidate = candles[i];
      var highPivot = true;
      var lowPivot = true;
      for (var j = i - leftBars; j <= i + rightBars; j++) {
        if (j == i) continue;
        if (candles[j].high > candidate.high) highPivot = false;
        if (candles[j].low < candidate.low) lowPivot = false;
        if (!highPivot && !lowPivot) break;
      }
      if (highPivot) candidates.add(candidate.high);
      if (lowPivot) candidates.add(candidate.low);
    }
    if (candidates.isEmpty) return const <double>[];
    final sorted = candidates..sort();
    if (!clusterTolerance.isFinite || clusterTolerance < 0) {
      throw ArgumentError.value(clusterTolerance, 'clusterTolerance');
    }
    final clusters = <List<double>>[];
    for (final level in sorted) {
      final distanceRatio = clusters.isEmpty
          ? double.infinity
          : (level - _mean(clusters.last)).abs() /
              level.abs().clamp(1e-12, double.infinity);
      if (clusters.isEmpty || distanceRatio > clusterTolerance) {
        clusters.add(<double>[level]);
      } else {
        clusters.last.add(level);
      }
    }
    final levels = clusters.map(_mean).toList()
      ..sort((a, b) => _clusterStrength(b, clusters)
          .compareTo(_clusterStrength(a, clusters)));
    if (maxLevels != null && levels.length > maxLevels) {
      levels.removeRange(maxLevels, levels.length);
    }
    levels.sort();
    return levels;
  }

  /// UP/DOWN/SIDEWAYS classification using close, EMA20 and RSI14.
  String trend(List<double> closes, {int emaPeriod = 20, int rsiPeriod = 14}) {
    _validatePeriod(emaPeriod);
    final values = emaSeries(closes, emaPeriod);
    final last = values.isEmpty ? null : values.last;
    final strength = rsi(closes, rsiPeriod);
    if (last == null || strength == null) return 'SIDEWAYS';
    if (closes.last > last && strength > 55) return 'UP';
    if (closes.last < last && strength < 45) return 'DOWN';
    return 'SIDEWAYS';
  }

  MarketSnapshot createSnapshot({
    required String symbol,
    required String timeframe,
    required List<Candle> candles,
    MarketTickerValues? ticker,
    double? fearGreedIndex,
    double? goldPrice,
    DateTime? generatedAt,
  }) {
    if (candles.isEmpty) throw ArgumentError('At least one candle is required');
    final closes =
        candles.map((candle) => candle.close).toList(growable: false);
    final latest = candles.last.close;
    return MarketSnapshot(
      symbol: symbol,
      timeframe: timeframe,
      generatedAt: (generatedAt ?? DateTime.now()).toUtc(),
      price: ticker?.lastPrice ?? latest,
      change24h: ticker?.change24h,
      volume24h: ticker?.volume24h,
      ema: <int, double>{
        for (final period in const <int>[9, 20, 50, 200])
          if (ema(closes, period) case final value?) period: value,
      },
      rsi: rsi(closes, 14),
      macd: macd(closes),
      bollinger: bollingerBands(closes),
      atr: atr(candles),
      pivotLevels: pivotLevels(candles, maxLevels: 12),
      trend: trend(closes),
      candles: List<Candle>.unmodifiable(candles),
      fearGreedIndex: fearGreedIndex,
      goldPrice: goldPrice,
    );
  }
}

/// Small adapter to avoid coupling the TA service to the HTTP service package.
class MarketTickerValues {
  const MarketTickerValues(
      {required this.lastPrice, this.change24h, this.volume24h});

  final double lastPrice;
  final double? change24h;
  final double? volume24h;
}

void _validatePeriod(int period) {
  if (period < 1) {
    throw ArgumentError.value(period, 'period', 'Must be positive');
  }
}

double _sqrt(double value) {
  if (value <= 0) return 0;
  var estimate = value;
  var next = (estimate + value / estimate) / 2;
  while ((next - estimate).abs() > 1e-12 * (next.abs() + 1)) {
    estimate = next;
    next = (estimate + value / estimate) / 2;
  }
  return next;
}

double _max3(double a, double b, double c) =>
    a > b ? (a > c ? a : c) : (b > c ? b : c);

double _mean(List<double> values) =>
    values.reduce((a, b) => a + b) / values.length;

double _clusterStrength(double level, List<List<double>> clusters) {
  for (final cluster in clusters) {
    if (_mean(cluster) == level) return cluster.length.toDouble();
  }
  return 0;
}
