import '../../domain/interfaces/market_data_source.dart';
import '../../models.dart';
import '../../services/market_service.dart';

/// Binance Spot: crypto OHLCV + 24h ticker.
class BinanceSpotSource implements MarketDataSource {
  BinanceSpotSource(this._market);

  final MarketService _market;

  @override
  String get id => 'binance_spot';

  @override
  bool supports(String symbol) {
    final upper = symbol.trim().toUpperCase();
    return upper != 'GOLD' && !MarketService.isYahooSymbol(upper);
  }

  @override
  Future<MarketQuote> quote(String symbol) async {
    final ticker = await _market.fetchTicker(symbol);
    return MarketQuote(
      symbol: ticker.symbol,
      price: ticker.lastPrice,
      source: id,
      changePercent: ticker.priceChangePercent,
      high24h: ticker.highPrice,
      low24h: ticker.lowPrice,
      volume24h: ticker.quoteVolume,
    );
  }

  @override
  Future<List<Candle>> candles(
    String symbol,
    String timeframe, {
    int limit = 200,
  }) =>
      _market.fetchKlines(symbol, timeframe, limit: limit);
}
