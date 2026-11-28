import '../../domain/interfaces/market_data_source.dart';
import '../../models.dart';
import '../providers/binance_spot_source.dart';
import '../providers/gold_source.dart';
import '../providers/yahoo_source.dart';
import '../../services/market_service.dart';

/// Picks the provider for a symbol and caches the last response briefly, so the
/// UI can show quotes without hammering the APIs during scrolling.
class MarketDataRepository {
  MarketDataRepository({required MarketService market, List<MarketDataSource>? sources})
      : _sources = sources ??
            <MarketDataSource>[
              BinanceSpotSource(market),
              YahooSource(market),
              GoldSource(market),
            ];

  final List<MarketDataSource> _sources;
  final Map<String, _QuoteEntry> _quoteCache = <String, _QuoteEntry>{};

  static const _quoteTtl = Duration(seconds: 30);

  MarketDataSource? sourceFor(String symbol) {
    for (final source in _sources) {
      if (source.supports(symbol)) return source;
    }
    return null;
  }

  bool supports(String symbol) => sourceFor(symbol) != null;

  Future<MarketQuote> quote(String symbol) async {
    final key = symbol.trim().toUpperCase();
    final cached = _quoteCache[key];
    if (cached != null &&
        DateTime.now().difference(cached.at) < _quoteTtl) {
      return cached.quote;
    }
    final source = sourceFor(key);
    if (source == null) {
      throw MarketServiceException('الرمز غير مدعوم: $symbol');
    }
    final quote = await source.quote(key);
    _quoteCache[key] = _QuoteEntry(quote, DateTime.now());
    return quote;
  }

  Future<List<Candle>> candles(
    String symbol,
    String timeframe, {
    int limit = 200,
  }) {
    final source = sourceFor(symbol);
    if (source == null) {
      throw MarketServiceException('الرمز غير مدعوم: $symbol');
    }
    return source.candles(symbol, timeframe, limit: limit);
  }
}

class _QuoteEntry {
  const _QuoteEntry(this.quote, this.at);
  final MarketQuote quote;
  final DateTime at;
}
