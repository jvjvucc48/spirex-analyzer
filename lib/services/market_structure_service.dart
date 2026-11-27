import '../models.dart';

/// Deterministic, candle-based market-structure observations.
/// These are mechanical definitions, not claims about institutional orders.
class StructureEvent {
  const StructureEvent({required this.type, required this.price,
    required this.candleTime, required this.confirmed, this.description = ''});
  final String type;
  final double price;
  final DateTime candleTime;
  final bool confirmed;
  final String description;

  Map<String, Object> toJson() => {'type': type, 'price': price,
    'candleTime': candleTime.toUtc().toIso8601String(),
    'confirmed': confirmed, 'description': description};
}

class MarketStructureService {
  const MarketStructureService();

  List<StructureEvent> analyze(List<Candle> candles,
      {int swingWidth = 3, double equalLevelTolerance = 0.0015}) {
    if (swingWidth < 1 || candles.length < swingWidth * 2 + 5) return const [];
    final highs = <int>[];
    final lows = <int>[];
    for (var i = swingWidth; i < candles.length - swingWidth; i++) {
      var isHigh = true, isLow = true;
      for (var j = i - swingWidth; j <= i + swingWidth; j++) {
        if (j == i) continue;
        if (candles[j].high >= candles[i].high) isHigh = false;
        if (candles[j].low <= candles[i].low) isLow = false;
      }
      if (isHigh) highs.add(i);
      if (isLow) lows.add(i);
    }
    final events = <StructureEvent>[];
    if (highs.length >= 2) {
      final previous = candles[highs[highs.length - 2]].high;
      final latest = candles[highs.last].high;
      if (previous > 0 && (latest - previous).abs() / previous <= equalLevelTolerance) {
        events.add(StructureEvent(type: 'EQUAL_HIGHS', price: (latest + previous) / 2,
          candleTime: candles[highs.last].openTime, confirmed: true));
      }
    }
    if (lows.length >= 2) {
      final previous = candles[lows[lows.length - 2]].low;
      final latest = candles[lows.last].low;
      if (previous > 0 && (latest - previous).abs() / previous <= equalLevelTolerance) {
        events.add(StructureEvent(type: 'EQUAL_LOWS', price: (latest + previous) / 2,
          candleTime: candles[lows.last].openTime, confirmed: true));
      }
    }
    if (highs.isNotEmpty && lows.isNotEmpty) {
      final last = candles.last;
      final swingHigh = candles[highs.last].high;
      final swingLow = candles[lows.last].low;
      if (last.close > swingHigh) {
        events.add(StructureEvent(type: 'BULLISH_BOS', price: swingHigh,
          candleTime: last.openTime, confirmed: true));
      } else if (last.close < swingLow) {
        events.add(StructureEvent(type: 'BEARISH_BOS', price: swingLow,
          candleTime: last.openTime, confirmed: true));
      }
      if (last.high > swingHigh && last.close < swingHigh) {
        events.add(StructureEvent(type: 'BEARISH_LIQUIDITY_SWEEP', price: swingHigh,
          candleTime: last.openTime, confirmed: true));
      }
      if (last.low < swingLow && last.close > swingLow) {
        events.add(StructureEvent(type: 'BULLISH_LIQUIDITY_SWEEP', price: swingLow,
          candleTime: last.openTime, confirmed: true));
      }
    }
    // Three-candle fair-value-gap heuristic. It is a price-imbalance marker,
    // not proof of unfilled institutional orders.
    for (var i = 2; i < candles.length; i++) {
      final a = candles[i - 2], c = candles[i];
      if (c.low > a.high) {
        events.add(StructureEvent(type: 'BULLISH_FVG', price: (c.low + a.high) / 2,
          candleTime: c.openTime, confirmed: true));
      } else if (c.high < a.low) {
        events.add(StructureEvent(type: 'BEARISH_FVG', price: (c.high + a.low) / 2,
          candleTime: c.openTime, confirmed: true));
      }
    }
    return List.unmodifiable(events);
  }
}
