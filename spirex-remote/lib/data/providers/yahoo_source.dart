import '../../domain/interfaces/market_data_source.dart';
import '../../models.dart';
import '../../services/market_service.dart';

/// Yahoo Finance provider for forex pairs and indices. Yahoo has no native 4h
/// interval; MarketService aggregates 1h candles into 4h buckets.
class YahooSource implements MarketDataSource {
  YahooSource(this._market);

  final MarketService _market;

  @override
  String get id => 'yahoo';

  @override
  bool supports(String symbol) => MarketService.isYahooSymbol(symbol);

  @override
  Future<MarketQuote> quote(String symbol) async {
    final chart = await _market.fetchYahooChart(symbol);
    return MarketQuote(
      symbol: chart.symbol,
      price: chart.lastPrice,
      source: id,
      changePercent: chart.changePercent,
      high24h: chart.high,
      low24h: chart.low,
    );
  }

  @override
  Future<List<Candle>> candles(
    String symbol,
    String timeframe, {
    int limit = 200,
  }) async {
    final chart = await _market.fetchYahooChart(
      symbol,
      interval: timeframe,
      range: _range(timeframe),
    );
    return chart.candles;
  }

  String _range(String timeframe) => switch (timeframe) {
        '1d' => '1y',
        '4h' => '3mo',
        _ => '1mo',
      };
}
