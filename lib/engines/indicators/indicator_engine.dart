import '../../domain/interfaces/market_data_source.dart';
import '../../models.dart';
import '../../services/ta_service.dart';

/// Wraps the pure TA calculations and builds the evidence block the AI reads.
/// Numbers in this block are computed locally, never by the model.
class IndicatorEngine {
  const IndicatorEngine({this.ta = const TaService()});

  final TaService ta;

  MarketSnapshot snapshot({
    required String symbol,
    required String timeframe,
    required List<Candle> candles,
    required MarketQuote quote,
    double? fearGreed,
    int maxCandles = 120,
  }) {
    final usable = candles.length > maxCandles
        ? candles.sublist(candles.length - maxCandles)
        : candles;
    return ta.createSnapshot(
      symbol: symbol,
      timeframe: timeframe,
      candles: usable,
      ticker: MarketTickerValues(
        lastPrice: quote.price,
        change24h: quote.changePercent,
        volume24h: quote.volume24h,
      ),
      fearGreedIndex: fearGreed,
    );
  }

  /// Human/LLM readable evidence block with every computed number.
  String describe({
    required String symbol,
    required String timeframe,
    required MarketSnapshot snapshot,
    required MarketQuote quote,
    required String fearGreedLabel,
    required List<String> multiTimeframeLines,
    required bool proMode,
  }) {
    final change = quote.changePercent;
    final recent = snapshot.candles.length > 6
        ? snapshot.candles.sublist(snapshot.candles.length - 6)
        : snapshot.candles;
    final candleLines = recent
        .map((candle) =>
            ' O=${candle.open} H=${candle.high} L=${candle.low} C=${candle.close} V=${candle.volume}')
        .join('\n');
    final ema = snapshot.ema.entries
        .map((entry) => 'EMA${entry.key}=${entry.value.toStringAsFixed(4)}')
        .join(', ');
    return '''
SYMBOL: $symbol
TIMEFRAME: $timeframe
MODE: ${proMode ? 'strong (PRO engine)' : 'normal'}
PRICE: ${quote.price}
24H CHANGE: ${change == null ? 'n/a' : '${change.toStringAsFixed(2)}%'}
24H HIGH / LOW: ${quote.high24h ?? 'n/a'} / ${quote.low24h ?? 'n/a'}
VOLUME 24H: ${quote.volume24h?.toStringAsFixed(2) ?? 'n/a'}
RSI(14): ${snapshot.rsi?.toStringAsFixed(2) ?? 'n/a'}
EMA: $ema
MACD: line=${snapshot.macd['macd']?.toStringAsFixed(4) ?? 'n/a'} signal=${snapshot.macd['signal']?.toStringAsFixed(4) ?? 'n/a'} hist=${snapshot.macd['histogram']?.toStringAsFixed(4) ?? 'n/a'}
BOLLINGER: upper=${snapshot.bollinger['upper']?.toStringAsFixed(2) ?? 'n/a'} middle=${snapshot.bollinger['middle']?.toStringAsFixed(2) ?? 'n/a'} lower=${snapshot.bollinger['lower']?.toStringAsFixed(2) ?? 'n/a'}
ATR(14): ${snapshot.atr?.toStringAsFixed(4) ?? 'n/a'}
TREND: ${snapshot.trend ?? 'n/a'}
PIVOT LEVELS: ${snapshot.pivotLevels.map((level) => level.toStringAsFixed(2)).join(', ')}
FEAR_GREED: $fearGreedLabel
MULTI-TIMEFRAME:
${multiTimeframeLines.join('\n')}
RECENT CANDLES (oldest → newest):
$candleLines
''';
  }
}
