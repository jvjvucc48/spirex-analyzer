import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../models.dart';

/// A normalized 24-hour ticker result returned by Binance.
class MarketTicker {
  const MarketTicker({
    required this.symbol,
    required this.lastPrice,
    required this.priceChangePercent,
    required this.highPrice,
    required this.lowPrice,
    required this.volume,
    required this.quoteVolume,
  });

  final String symbol;
  final double lastPrice;
  final double priceChangePercent;
  final double highPrice;
  final double lowPrice;
  final double volume;
  final double quoteVolume;

  factory MarketTicker.fromJson(Map<String, dynamic> json) => MarketTicker(
        symbol: _requiredString(json, 'symbol'),
        lastPrice: _requiredDouble(json, 'lastPrice'),
        priceChangePercent: _requiredDouble(json, 'priceChangePercent'),
        highPrice: _requiredDouble(json, 'highPrice'),
        lowPrice: _requiredDouble(json, 'lowPrice'),
        volume: _requiredDouble(json, 'volume'),
        quoteVolume: _requiredDouble(json, 'quoteVolume'),
      );
}

class FearGreedReading {
  const FearGreedReading(
      {required this.value, required this.classification, this.timestamp});

  final int value;
  final String classification;
  final DateTime? timestamp;
}

class GoldPrice {
  const GoldPrice(
      {required this.price, required this.currency, this.updatedAt});

  final double price;
  final String currency;
  final DateTime? updatedAt;
}

/// Normalized chart result from Yahoo Finance (forex and indices).
class YahooChart {
  const YahooChart({
    required this.symbol,
    required this.lastPrice,
    required this.changePercent,
    required this.high,
    required this.low,
    required this.candles,
  });

  final String symbol;
  final double lastPrice;
  final double changePercent;
  final double high;
  final double low;
  final List<Candle> candles;
}

/// Minimal stable fields from CoinGecko market and trending responses.
class CoinMarketAsset {
  const CoinMarketAsset({
    required this.id,
    required this.symbol,
    required this.name,
    this.marketCapRank,
    this.currentPrice,
    this.priceChangePercentage24h,
    this.imageUrl,
    this.sparkline7d = const <double>[],
  });

  final String id;
  final String symbol;
  final String name;
  final int? marketCapRank;
  final double? currentPrice;
  final double? priceChangePercentage24h;
  final String? imageUrl;
  final List<double> sparkline7d;

  factory CoinMarketAsset.fromJson(Map<String, dynamic> json) =>
      CoinMarketAsset(
        id: json['id']?.toString() ?? '',
        symbol: json['symbol']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        marketCapRank: _optionalInt(json['market_cap_rank']),
        currentPrice: _optionalDouble(json['current_price']),
        priceChangePercentage24h: _optionalDouble(
          json['price_change_percentage_24h'] ??
              json['price_change_percentage_24h_in_currency'],
        ),
        imageUrl: json['image']?.toString(),
        sparkline7d: json['sparkline7d'] is List
            ? (json['sparkline7d'] as List)
                .map((value) => _parseDouble(value, 'sparkline'))
                .toList(growable: false)
            : const <double>[],
      );
}

/// Public market-data HTTP client. It makes no authenticated requests and holds
/// no API credentials. Inject [client] in tests; call [close] when it is owned.
class MarketService {
  MarketService({
    http.Client? client,
    this.timeout = const Duration(seconds: 12),
    this.binanceBaseUrl = 'https://api.binance.com',
    this.binanceFuturesBaseUrl = 'https://fapi.binance.com',
    this.alternativeMeBaseUrl = 'https://api.alternative.me',
    this.goldApiBaseUrl = 'https://api.gold-api.com',
    this.coinGeckoBaseUrl = 'https://api.coingecko.com/api/v3',
    this.yahooBaseUrl = yahooFinanceBaseUrl,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null {
    if (timeout <= Duration.zero) throw ArgumentError.value(timeout, 'timeout');
  }

  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;
  final String binanceBaseUrl;
  final String binanceFuturesBaseUrl;
  final String alternativeMeBaseUrl;
  final String goldApiBaseUrl;
  final String coinGeckoBaseUrl;
  final String yahooBaseUrl;

  /// True when [symbol] is a Yahoo Finance instrument (forex/index).
  static bool isYahooSymbol(String symbol) {
    final normalized = symbol.trim().toUpperCase();
    return normalized.endsWith('=X') || normalized.startsWith('^');
  }

  Future<MarketTicker> fetchTicker(String symbol) async {
    if (isYahooSymbol(symbol)) {
      throw const MarketServiceException(
          'استخدم fetchYahooChart لرموز الفوركس والمؤشرات.');
    }
    final normalized = _normalizeSymbol(symbol);
    final json = await _getJson(
        _uri(binanceBaseUrl, '/api/v3/ticker/24hr', {'symbol': normalized}));
    return MarketTicker.fromJson(_asMap(json));
  }

  /// Fetches a spot price for crypto pairs, Yahoo forex/indices symbols, or the
  /// app's GOLD symbol. Gold is quoted through gold-api; Binance ticker methods
  /// remain crypto-only.
  Future<double> fetchPrice(String symbol) async {
    final normalized = symbol.trim().toUpperCase();
    if (normalized == 'GOLD') {
      return (await fetchGoldPrice()).price;
    }
    if (isYahooSymbol(normalized)) {
      return (await fetchYahooChart(normalized)).lastPrice;
    }
    return (await fetchTicker(normalized)).lastPrice;
  }

  Future<List<Candle>> fetchKlines(
    String symbol,
    String interval, {
    int limit = 500,
    DateTime? startTime,
    DateTime? endTime,
  }) async {
    final upper = symbol.trim().toUpperCase();
    if (isYahooSymbol(upper)) {
      final chart = await fetchYahooChart(upper,
          interval: interval, range: _yahooRangeForLimit(limit));
      return chart.candles;
    }
    final normalized = _normalizeSymbol(symbol);
    final validInterval = _validateInterval(interval);
    if (limit < 1 || limit > 1000) {
      throw ArgumentError.value(
          limit, 'limit', 'Binance accepts 1–1000 candles');
    }
    if (startTime != null && endTime != null && !startTime.isBefore(endTime)) {
      throw ArgumentError('startTime must be earlier than endTime');
    }
    final params = <String, String>{
      'symbol': normalized,
      'interval': validInterval,
      'limit': '$limit',
      if (startTime != null)
        'startTime': '${startTime.toUtc().millisecondsSinceEpoch}',
      if (endTime != null)
        'endTime': '${endTime.toUtc().millisecondsSinceEpoch}',
    };
    final json = await _getJson(_uri(binanceBaseUrl, '/api/v3/klines', params));
    if (json is! List) {
      throw const FormatException('Binance klines response was not an array');
    }
    return json.map((row) {
      if (row is! List) {
        throw const FormatException('Invalid Binance kline row');
      }
      return Candle.fromBinanceKline(row);
    }).toList(growable: false);
  }

  /// Fetches USD-M perpetual futures candles from Binance Futures.
  /// This is deliberately separate from Spot data to prevent market mixing.
  Future<List<Candle>> fetchFuturesKlines(
    String symbol,
    String interval, {
    int limit = 500,
    DateTime? startTime,
    DateTime? endTime,
  }) async {
    final normalized = _normalizeSymbol(symbol);
    final validInterval = _validateInterval(interval);
    if (limit < 1 || limit > 1500) {
      throw ArgumentError.value(limit, 'limit', 'Futures accepts 1–1500 candles');
    }
    if (startTime != null && endTime != null && !startTime.isBefore(endTime)) {
      throw ArgumentError('startTime must be earlier than endTime');
    }
    final params = <String, String>{
      'symbol': normalized,
      'interval': validInterval,
      'limit': '$limit',
      if (startTime != null) 'startTime': '${startTime.toUtc().millisecondsSinceEpoch}',
      if (endTime != null) 'endTime': '${endTime.toUtc().millisecondsSinceEpoch}',
    };
    final json = await _getJson(_uri(binanceFuturesBaseUrl, '/fapi/v1/klines', params));
    if (json is! List) throw const FormatException('Futures klines response was not an array');
    return json.map((row) {
      if (row is! List) throw const FormatException('Invalid Futures kline row');
      return Candle.fromBinanceKline(row);
    }).toList(growable: false);
  }

  /// Futures 24-hour ticker, kept distinct from the Spot ticker.
  Future<MarketTicker> fetchFuturesTicker(String symbol) async {
    final normalized = _normalizeSymbol(symbol);
    final json = await _getJson(_uri(binanceFuturesBaseUrl, '/fapi/v1/ticker/24hr', {'symbol': normalized}));
    return MarketTicker.fromJson(_asMap(json));
  }

  /// Funding and open-interest context for USD-M perpetual futures.
  Future<Map<String, double?>> fetchFuturesContext(String symbol) async {
    final normalized = _normalizeSymbol(symbol);
    final results = await Future.wait([
      _getJson(_uri(binanceFuturesBaseUrl, '/fapi/v1/premiumIndex', {'symbol': normalized})),
      _getJson(_uri(binanceFuturesBaseUrl, '/fapi/v1/openInterest', {'symbol': normalized})),
    ]);
    final funding = _asMap(results[0]);
    final interest = _asMap(results[1]);
    return {
      'fundingRate': _optionalDouble(funding['lastFundingRate']),
      'openInterest': _optionalDouble(interest['openInterest']),
    };
  }

  /// Gold OHLC candles via Yahoo's XAUUSD=X instrument. This is a fallback
  /// public feed, not an exchange-grade consolidated gold feed.
  Future<YahooChart> fetchGoldChart({String interval = '1h', String range = '3mo'}) =>
      fetchYahooChart('XAUUSD=X', interval: interval, range: range);

  /// Fetches an OHLCV chart for a forex pair or index from Yahoo Finance.
  /// The real app uses `query1.finance.yahoo.com/v8/finance/chart` with a
  /// browser User-Agent.
  Future<YahooChart> fetchYahooChart(
    String symbol, {
    String interval = '1h',
    String range = '7d',
  }) async {
    final normalized = symbol.trim().toUpperCase();
    final yahooInterval = _yahooInterval(interval);
    final json = await _getJsonWithHeaders(
      Uri.parse('$yahooBaseUrl/$normalized'
          '?interval=$yahooInterval&range=$range'),
      headers: {
        'Accept': 'application/json',
        'User-Agent': 'Mozilla/5.0',
      },
    );
    final root = _asMap(json);
    final chart = root['chart'];
    if (chart is! Map) {
      throw const FormatException('Yahoo Finance response had no chart');
    }
    final result = _asMap(chart)['result'];
    if (result is! List || result.isEmpty) {
      throw const MarketServiceException(
          'لا توجد بيانات لهذا الرمز',
          statusCode: 404);
    }
    final item = _asMap(result.first);
    final meta = _asMap(item['meta'] ?? const <String, dynamic>{});
    final timestamps = item['timestamp'];
    final indicators = _asMap(item['indicators'] ?? const <String, dynamic>{});
    final quotes = indicators['quote'];
    if (quotes is! List || quotes.isEmpty) {
      throw const FormatException('Yahoo Finance response had no quotes');
    }
    final quote = _asMap(quotes.first);

    final opens = _yahooNumbers(quote['open']);
    final highs = _yahooNumbers(quote['high']);
    final lows = _yahooNumbers(quote['low']);
    final closes = _yahooNumbers(quote['close']);
    final volumes = _yahooNumbers(quote['volume']);
    final stamps = timestamps is List
        ? timestamps.map((value) => _optionalInt(value)).toList()
        : <int?>[];

    final candles = <Candle>[];
    final count = closes.length;
    for (var i = 0; i < count; i++) {
      final close = closes[i];
      if (close == null) continue;
      final open = i < opens.length ? opens[i] : close;
      final high = i < highs.length ? highs[i] : close;
      final low = i < lows.length ? lows[i] : close;
      final volume = i < volumes.length ? (volumes[i] ?? 0.0) : 0.0;
      final stamp = i < stamps.length ? stamps[i] : null;
      candles.add(Candle(
        openTime: stamp == null
            ? DateTime.fromMillisecondsSinceEpoch(i, isUtc: true)
            : DateTime.fromMillisecondsSinceEpoch(stamp, isUtc: true),
        open: open ?? close,
        high: high ?? close,
        low: low ?? close,
        close: close,
        volume: volume,
      ));
    }
    if (candles.isEmpty) {
      throw const MarketServiceException('لا توجد بيانات لهذا الرمز');
    }

    // Yahoo has no native 4h interval: aggregate 1h candles into 4h buckets.
    final effective = interval == '4h'
        ? _aggregateCandles(candles, 4)
        : candles;

    final previousClose = _optionalDouble(meta['chartPreviousClose']);
    final last = effective.last.close;
    final changePercent =
        previousClose == null || previousClose == 0
            ? 0.0
            : (last - previousClose) / previousClose * 100;

    return YahooChart(
      symbol: normalized,
      lastPrice: _optionalDouble(meta['regularMarketPrice']) ?? last,
      changePercent: changePercent,
      high: _optionalDouble(meta['regularMarketDayHigh']) ?? last,
      low: _optionalDouble(meta['regularMarketDayLow']) ?? last,
      candles: List<Candle>.unmodifiable(effective),
    );
  }

  Future<FearGreedReading> fetchFearGreedIndex() async {
    final json =
        await _getJson(_uri(alternativeMeBaseUrl, '/fng/', {'limit': '1'}));
    final root = _asMap(json);
    final data = root['data'];
    if (data is! List || data.isEmpty) {
      throw const FormatException('Fear & Greed response had no data');
    }
    final reading = _asMap(data.first);
    final value = int.tryParse(reading['value']?.toString() ?? '');
    if (value == null || value < 0 || value > 100) {
      throw const FormatException(
          'Fear & Greed value must be between 0 and 100');
    }
    final timestamp = DateTime.tryParse(reading['timestamp']?.toString() ?? '');
    return FearGreedReading(
      value: value,
      classification: reading['value_classification']?.toString() ?? 'Unknown',
      timestamp: timestamp,
    );
  }

  /// Retrieves spot gold in [currency] using gold-api's /price/{metal}/{currency}
  /// endpoint (XAU by default). The API is unauthenticated for supported routes.
  Future<GoldPrice> fetchGoldPrice(
      {String currency = 'USD', String metal = 'XAU'}) async {
    final normalizedCurrency = currency.trim().toUpperCase();
    final normalizedMetal = metal.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(normalizedCurrency) ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(normalizedMetal)) {
      throw ArgumentError('metal and currency must be 3-letter codes');
    }
    final json =
        await _getJson(_uri(goldApiBaseUrl, '/price/$normalizedMetal'));
    final root = _asMap(json);
    final priceValue = root['price'] ?? root['price_gram_24k'];
    if (priceValue == null) {
      throw const FormatException('Gold API response did not include a price');
    }
    final updatedValue =
        root['updatedAt'] ?? root['updated_at'] ?? root['timestamp'];
    DateTime? updatedAt;
    if (updatedValue is num) {
      final milliseconds = updatedValue.toInt() < 1000000000000
          ? updatedValue.toInt() * 1000
          : updatedValue.toInt();
      updatedAt =
          DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
    } else if (updatedValue != null) {
      updatedAt = DateTime.tryParse(updatedValue.toString())?.toUtc();
    }
    return GoldPrice(
      price: _parseDouble(priceValue, 'price'),
      currency: root['currency']?.toString() ?? normalizedCurrency,
      updatedAt: updatedAt,
    );
  }

  Future<List<CoinMarketAsset>> fetchTopCoins({
    String currency = 'usd',
    int perPage = 20,
    int page = 1,
    bool sparkline = false,
  }) async {
    if (perPage < 1 || perPage > 250 || page < 1) {
      throw ArgumentError('perPage must be 1–250 and page must be positive');
    }
    final json = await _getJson(_uri(coinGeckoBaseUrl, '/coins/markets', {
      'vs_currency': currency.trim().toLowerCase(),
      'order': 'market_cap_desc',
      'per_page': '$perPage',
      'page': '$page',
      'sparkline': sparkline ? 'true' : 'false',
      'price_change_percentage': '24h',
    }));
    if (json is! List) {
      throw const FormatException(
          'CoinGecko markets response was not an array');
    }
    return json
        .map((item) => _marketAsset(_asMap(item)))
        .toList(growable: false);
  }

  Future<List<CoinMarketAsset>> fetchTrendingCoins() async {
    final json = await _getJson(_uri(coinGeckoBaseUrl, '/search/trending'));
    final root = _asMap(json);
    final coins = root['coins'];
    if (coins is! List) {
      throw const FormatException(
          'CoinGecko trending response had no coins array');
    }
    return coins.map((item) {
      final wrapper = _asMap(item);
      final coin = _asMap(wrapper['item']);
      return _marketAsset(coin);
    }).toList(growable: false);
  }

  Future<Object?> _getJson(Uri uri) =>
      _getJsonWithHeaders(uri, headers: const {'Accept': 'application/json'});

  Future<Object?> _getJsonWithHeaders(Uri uri,
      {required Map<String, String> headers}) async {
    late http.Response response;
    try {
      response =
          await _client.get(uri, headers: headers).timeout(timeout);
    } on TimeoutException {
      throw MarketServiceException(
          'Request timed out after ${timeout.inSeconds}s: ${uri.host}');
    } on http.ClientException catch (error) {
      throw MarketServiceException(
          'Network error contacting ${uri.host}: ${error.message}');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = response.body.length > 400
          ? '${response.body.substring(0, 400)}…'
          : response.body;
      throw MarketServiceException(
        'HTTP ${response.statusCode} from ${uri.host}${body.isEmpty ? '' : ': $body'}',
        statusCode: response.statusCode,
      );
    }
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException catch (error) {
      throw MarketServiceException(
          'Invalid JSON from ${uri.host}: ${error.message}');
    }
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

class MarketServiceException implements Exception {
  const MarketServiceException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'MarketServiceException: $message';
}

Uri _uri(String base, String path, [Map<String, String>? query]) {
  final uri = Uri.parse(base);
  if (uri.scheme != 'https' && uri.scheme != 'http') {
    throw ArgumentError.value(base, 'baseUrl', 'Must be an HTTP(S) URL');
  }
  return uri.replace(
      path: '${uri.path.replaceFirst(RegExp(r'/$'), '')}$path',
      queryParameters: query);
}

String _normalizeSymbol(String symbol) {
  final normalized =
      symbol.trim().toUpperCase().replaceAll('/', '').replaceAll('-', '');
  if (!RegExp(r'^[A-Z0-9]{5,20}$').hasMatch(normalized)) {
    throw ArgumentError.value(
        symbol, 'symbol', 'Expected a valid Binance pair, e.g. BTCUSDT');
  }
  return normalized;
}

String _validateInterval(String interval) {
  const units = <String>{'m', 'h', 'd', 'w', 'M'};
  final match = RegExp(r'^(\d+)([mhdwM])$').firstMatch(interval);
  if (match == null ||
      !units.contains(match.group(2)) ||
      int.parse(match.group(1)!) < 1) {
    throw ArgumentError.value(
        interval, 'interval', 'Unsupported Binance kline interval');
  }
  return interval;
}

CoinMarketAsset _marketAsset(Map<String, dynamic> json) {
  final sparklineRaw = json['sparkline_in_7d'];
  final prices = sparklineRaw is Map ? sparklineRaw['price'] : null;
  return CoinMarketAsset(
    id: json['id']?.toString() ?? '',
    symbol: json['symbol']?.toString() ?? '',
    name: json['name']?.toString() ?? '',
    marketCapRank: _optionalInt(json['market_cap_rank']),
    currentPrice: _optionalDouble(json['current_price']),
    priceChangePercentage24h: _optionalDouble(
      json['price_change_percentage_24h'] ??
          json['price_change_percentage_24h_in_currency'],
    ),
    imageUrl: json['image']?.toString(),
    sparkline7d: prices is List
        ? prices.map((value) => _parseDouble(value, 'sparkline')).toList()
        : const <double>[],
  );
}

List<double?> _yahooNumbers(Object? value) => value is List
    ? value.map((item) => _optionalDouble(item)).toList(growable: false)
    : const <double?>[];

/// Groups [bucket] consecutive candles into one OHLCV candle.
List<Candle> _aggregateCandles(List<Candle> candles, int bucket) {
  if (bucket < 2 || candles.length < bucket) return candles;
  final bucketMs = bucket * 60 * 60 * 1000;
  final groups = <int, List<Candle>>{};
  for (final candle in candles) {
    final key = candle.openTime.toUtc().millisecondsSinceEpoch ~/ bucketMs;
    groups.putIfAbsent(key, () => <Candle>[]).add(candle);
  }
  final output = <Candle>[];
  final keys = groups.keys.toList()..sort();
  for (final key in keys) {
    final slice = groups[key]!;
    if (slice.isEmpty) continue;
    output.add(Candle(
      openTime: slice.first.openTime,
      closeTime: slice.last.closeTime,
      open: slice.first.open,
      high: slice.map((candle) => candle.high).reduce((a, b) => a > b ? a : b),
      low: slice.map((candle) => candle.low).reduce((a, b) => a < b ? a : b),
      close: slice.last.close,
      volume: slice.fold(0.0, (sum, candle) => sum + candle.volume),
    ));
  }
  return output;
}

String _yahooInterval(String interval) {
  const allowed = <String>{'1m', '5m', '15m', '30m', '1h', '1d', '1wk'};
  if (allowed.contains(interval)) return interval;
  return '1h';
}

String _yahooRangeForLimit(int limit) {
  if (limit <= 100) return '7d';
  if (limit <= 300) return '1mo';
  return '6mo';
}

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  throw FormatException('Expected JSON object, got ${value.runtimeType}');
}

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) throw FormatException('Missing field: $key');
  return value.toString();
}

double _requiredDouble(Map<String, dynamic> json, String key) =>
    _parseDouble(json[key], key);

double _parseDouble(Object? value, String field) {
  final parsed = value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');
  if (parsed == null || !parsed.isFinite) {
    throw FormatException('Invalid numeric field: $field');
  }
  return parsed;
}

double? _optionalDouble(Object? value) =>
    value == null ? null : _parseDouble(value, 'optional');

int? _optionalInt(Object? value) {
  if (value == null) return null;
  final parsed = value is num ? value.toInt() : int.tryParse(value.toString());
  if (parsed == null) throw FormatException('Invalid integer field: $value');
  return parsed;
}
