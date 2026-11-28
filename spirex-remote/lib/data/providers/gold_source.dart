import '../../domain/interfaces/market_data_source.dart';
import '../../models.dart';
import '../../services/market_service.dart';
import 'yahoo_source.dart';

/// Combines the gold-api USD spot quote with public XAUUSD=X candles from Yahoo.
class GoldSource implements MarketDataSource {
  GoldSource(this._market) : _yahoo = YahooSource(_market);

  final MarketService _market;
  final YahooSource _yahoo;

  @override
  String get id => 'gold';

  @override
  bool supports(String symbol) => symbol.trim().toUpperCase() == 'GOLD';

  @override
  Future<MarketQuote> quote(String symbol) async {
    final gold = await _market.fetchGoldPrice();
    return MarketQuote(
      symbol: 'GOLD',
      price: gold.price,
      source: id,
    );
  }

  @override
  Future<List<Candle>> candles(
    String symbol,
    String timeframe, {
    int limit = 200,
  }) =>
      _yahoo.candles('XAUUSD=X', timeframe, limit: limit);
}
