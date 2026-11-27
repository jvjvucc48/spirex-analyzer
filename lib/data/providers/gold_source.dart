import '../../domain/interfaces/market_data_source.dart';
import '../../models.dart';
import '../../services/market_service.dart';

/// Gold provider. gold-api serves a spot quote only; candle requests return an
/// empty list so the data-quality gate reports DATA_INVALID until Phase 03 adds
/// a real gold candle feed.
class GoldSource implements MarketDataSource {
  GoldSource(this._market);

  final MarketService _market;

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
  }) async =>
      const <Candle>[];
}
