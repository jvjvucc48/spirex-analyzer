import '../../models.dart';

/// Unified quote shape for every market source.
class MarketQuote {
  const MarketQuote({
    required this.symbol,
    required this.price,
    required this.source,
    this.changePercent,
    this.high24h,
    this.low24h,
    this.volume24h,
  });

  final String symbol;
  final double price;
  final String source;
  final double? changePercent;
  final double? high24h;
  final double? low24h;
  final double? volume24h;
}

/// Contract every market data provider implements. The repository picks the
/// source by symbol, so adding a market never touches the analysis pipeline.
abstract interface class MarketDataSource {
  /// Stable provider id, e.g. `binance_spot`, `yahoo`, `gold`.
  String get id;

  /// Whether this provider serves [symbol].
  bool supports(String symbol);

  Future<MarketQuote> quote(String symbol);

  Future<List<Candle>> candles(
    String symbol,
    String timeframe, {
    int limit = 200,
  });
}
