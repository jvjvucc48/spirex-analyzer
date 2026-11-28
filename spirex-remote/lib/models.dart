import 'dart:convert';

/// A single OHLCV candle. Timestamps are UTC instants.
class Candle {
  const Candle({
    required this.openTime,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
    this.closeTime,
  });

  final DateTime openTime;
  final DateTime? closeTime;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  factory Candle.fromJson(Map<String, dynamic> json) => Candle(
        openTime: _dateTime(json['openTime'] ?? json['open_time']),
        closeTime: _optionalDateTime(json['closeTime'] ?? json['close_time']),
        open: _number(json['open']),
        high: _number(json['high']),
        low: _number(json['low']),
        close: _number(json['close']),
        volume: _number(json['volume']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'openTime': openTime.toUtc().toIso8601String(),
        if (closeTime != null)
          'closeTime': closeTime!.toUtc().toIso8601String(),
        'open': open,
        'high': high,
        'low': low,
        'close': close,
        'volume': volume,
      };

  /// Binance REST klines are positional arrays; numeric fields may be strings.
  factory Candle.fromBinanceKline(List<dynamic> row) {
    if (row.length < 6) {
      throw const FormatException(
          'Binance kline must contain at least 6 fields');
    }
    return Candle(
      openTime:
          DateTime.fromMillisecondsSinceEpoch(_integer(row[0]), isUtc: true),
      open: _number(row[1]),
      high: _number(row[2]),
      low: _number(row[3]),
      close: _number(row[4]),
      volume: _number(row[5]),
      closeTime: row.length > 6
          ? DateTime.fromMillisecondsSinceEpoch(_integer(row[6]), isUtc: true)
          : null,
    );
  }
}

/// Consolidated market and indicator state for one symbol/timeframe.
class MarketSnapshot {
  const MarketSnapshot({
    required this.symbol,
    required this.timeframe,
    required this.generatedAt,
    required this.price,
    this.change24h,
    this.volume24h,
    this.ema = const <int, double>{},
    this.rsi,
    this.macd = const <String, double?>{},
    this.bollinger = const <String, double?>{},
    this.atr,
    this.pivotLevels = const <double>[],
    this.trend,
    this.candles = const <Candle>[],
    this.fearGreedIndex,
    this.goldPrice,
  });

  final String symbol;
  final String timeframe;
  final DateTime generatedAt;
  final double price;
  final double? change24h;
  final double? volume24h;
  final Map<int, double> ema;
  final double? rsi;
  final Map<String, double?> macd;
  final Map<String, double?> bollinger;
  final double? atr;
  final List<double> pivotLevels;
  final String? trend;
  final List<Candle> candles;
  final double? fearGreedIndex;
  final double? goldPrice;

  factory MarketSnapshot.fromJson(Map<String, dynamic> json) => MarketSnapshot(
        symbol: _string(json['symbol']),
        timeframe: _string(json['timeframe']),
        generatedAt: _dateTime(json['generatedAt'] ?? json['generated_at']),
        price: _number(json['price']),
        change24h: _optionalNumber(json['change24h'] ?? json['change_24h']),
        volume24h: _optionalNumber(json['volume24h'] ?? json['volume_24h']),
        ema: _intDoubleMap(json['ema']),
        rsi: _optionalNumber(json['rsi']),
        macd: _stringNullableDoubleMap(json['macd']),
        bollinger: _stringNullableDoubleMap(json['bollinger']),
        atr: _optionalNumber(json['atr']),
        pivotLevels: _doubleList(json['pivotLevels'] ?? json['pivot_levels']),
        trend: json['trend'] as String?,
        candles: _objectList(json['candles'], Candle.fromJson),
        fearGreedIndex:
            _optionalNumber(json['fearGreedIndex'] ?? json['fear_greed_index']),
        goldPrice: _optionalNumber(json['goldPrice'] ?? json['gold_price']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'symbol': symbol,
        'timeframe': timeframe,
        'generatedAt': generatedAt.toUtc().toIso8601String(),
        'price': price,
        if (change24h != null) 'change24h': change24h,
        if (volume24h != null) 'volume24h': volume24h,
        'ema': ema.map((key, value) => MapEntry(key.toString(), value)),
        if (rsi != null) 'rsi': rsi,
        'macd': macd,
        'bollinger': bollinger,
        if (atr != null) 'atr': atr,
        'pivotLevels': pivotLevels,
        if (trend != null) 'trend': trend,
        'candles': candles.map((candle) => candle.toJson()).toList(),
        if (fearGreedIndex != null) 'fearGreedIndex': fearGreedIndex,
        if (goldPrice != null) 'goldPrice': goldPrice,
      };
}

class TradePlan {
  const TradePlan({
    required this.symbol,
    required this.direction,
    required this.entry,
    required this.stopLoss,
    required this.takeProfits,
    this.riskReward,
    this.rationale,
    this.createdAt,
  });

  final String symbol;
  final String direction;
  final double entry;
  final double stopLoss;
  final List<double> takeProfits;
  final double? riskReward;
  final String? rationale;
  final DateTime? createdAt;

  factory TradePlan.fromJson(Map<String, dynamic> json) => TradePlan(
        symbol: _string(json['symbol']),
        direction: _string(json['direction']),
        entry: _number(json['entry']),
        stopLoss: _number(json['stopLoss'] ?? json['stop_loss']),
        takeProfits: _doubleList(json['takeProfits'] ?? json['take_profits']),
        riskReward: _optionalNumber(json['riskReward'] ?? json['risk_reward']),
        rationale: json['rationale'] as String?,
        createdAt: _optionalDateTime(json['createdAt'] ?? json['created_at']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'symbol': symbol,
        'direction': direction,
        'entry': entry,
        'stopLoss': stopLoss,
        'takeProfits': takeProfits,
        if (riskReward != null) 'riskReward': riskReward,
        if (rationale != null) 'rationale': rationale,
        if (createdAt != null)
          'createdAt': createdAt!.toUtc().toIso8601String(),
      };
}

class AnalysisRecord {
  const AnalysisRecord({
    required this.id,
    required this.symbol,
    required this.timeframe,
    required this.createdAt,
    required this.summary,
    this.snapshot,
    this.tradePlan,
    this.score,
  });

  final String id;
  final String symbol;
  final String timeframe;
  final DateTime createdAt;
  final String summary;
  final MarketSnapshot? snapshot;
  final TradePlan? tradePlan;
  final double? score;

  factory AnalysisRecord.fromJson(Map<String, dynamic> json) => AnalysisRecord(
        id: _string(json['id']),
        symbol: _string(json['symbol']),
        timeframe: _string(json['timeframe']),
        createdAt: _dateTime(json['createdAt'] ?? json['created_at']),
        summary: _string(json['summary']),
        snapshot: json['snapshot'] == null
            ? null
            : MarketSnapshot.fromJson(_asMap(json['snapshot'])),
        tradePlan: json['tradePlan'] == null && json['trade_plan'] == null
            ? null
            : TradePlan.fromJson(
                _asMap(json['tradePlan'] ?? json['trade_plan'])),
        score: _optionalNumber(json['score']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'symbol': symbol,
        'timeframe': timeframe,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'summary': summary,
        if (snapshot != null) 'snapshot': snapshot!.toJson(),
        if (tradePlan != null) 'tradePlan': tradePlan!.toJson(),
        if (score != null) 'score': score,
      };
}

class NewsItem {
  const NewsItem({
    required this.title,
    required this.url,
    required this.publishedAt,
    this.source,
    this.summary,
    this.imageUrl,
    this.sentiment,
  });

  final String title;
  final String url;
  final DateTime publishedAt;
  final String? source;
  final String? summary;
  final String? imageUrl;
  final String? sentiment;

  factory NewsItem.fromJson(Map<String, dynamic> json) => NewsItem(
        title: _string(json['title']),
        url: _string(json['url']),
        publishedAt: _dateTime(json['publishedAt'] ?? json['published_at']),
        source: json['source'] as String?,
        summary: json['summary'] as String?,
        imageUrl: (json['imageUrl'] ?? json['image_url']) as String?,
        sentiment: json['sentiment'] as String?,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'url': url,
        'publishedAt': publishedAt.toUtc().toIso8601String(),
        if (source != null) 'source': source,
        if (summary != null) 'summary': summary,
        if (imageUrl != null) 'imageUrl': imageUrl,
        if (sentiment != null) 'sentiment': sentiment,
      };
}

/// A trade the agent is watching. Checked every 5 minutes; status moves
/// watching → triggered → completed when entry/stop/targets are hit.
class WatchedTrade {
  const WatchedTrade({
    required this.id,
    required this.symbol,
    required this.timeframe,
    required this.createdAt,
    required this.status,
    this.entryLow,
    this.entryHigh,
    this.stopLoss,
    this.target1,
    this.target2,
    this.decision,
    this.message,
    this.entryTriggered = false,
    this.target1Triggered = false,
  });

  final String id;
  final String symbol;
  final String timeframe;
  final DateTime createdAt;
  final String status; // watching | triggered | completed
  final double? entryLow;
  final double? entryHigh;
  final double? stopLoss;
  final double? target1;
  final double? target2;
  final String? decision;
  final String? message;
  final bool entryTriggered;
  final bool target1Triggered;

  WatchedTrade copyWith({
    String? status,
    String? message,
    bool? entryTriggered,
    bool? target1Triggered,
  }) =>
      WatchedTrade(
        id: id,
        symbol: symbol,
        timeframe: timeframe,
        createdAt: createdAt,
        status: status ?? this.status,
        entryLow: entryLow,
        entryHigh: entryHigh,
        stopLoss: stopLoss,
        target1: target1,
        target2: target2,
        decision: decision,
        message: message ?? this.message,
        entryTriggered: entryTriggered ?? this.entryTriggered,
        target1Triggered: target1Triggered ?? this.target1Triggered,
      );

  factory WatchedTrade.fromJson(Map<String, dynamic> json) => WatchedTrade(
        id: _string(json['id']),
        symbol: _string(json['symbol']),
        timeframe: _string(json['timeframe']),
        createdAt: _dateTime(json['createdAt'] ?? json['created_at']),
        status: json['status']?.toString().isNotEmpty == true
            ? json['status'].toString()
            : 'watching',
        entryLow: _optionalNumber(json['entryLow'] ?? json['entry_low']),
        entryHigh: _optionalNumber(json['entryHigh'] ?? json['entry_high']),
        stopLoss: _optionalNumber(json['stopLoss'] ?? json['stop_loss']),
        target1: _optionalNumber(json['target1']),
        target2: _optionalNumber(json['target2']),
        decision: json['decision'] as String?,
        message: json['message'] as String?,
        entryTriggered: json['entryTriggered'] == true,
        target1Triggered: json['target1Triggered'] == true,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'symbol': symbol,
        'timeframe': timeframe,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'status': status,
        if (entryLow != null) 'entryLow': entryLow,
        if (entryHigh != null) 'entryHigh': entryHigh,
        if (stopLoss != null) 'stopLoss': stopLoss,
        if (target1 != null) 'target1': target1,
        if (target2 != null) 'target2': target2,
        if (decision != null) 'decision': decision,
        if (message != null) 'message': message,
        'entryTriggered': entryTriggered,
        'target1Triggered': target1Triggered,
      };
}

/// Aggregated statistics for one named Playbook pattern.
class PlaybookStat {
  const PlaybookStat({
    required this.name,
    required this.winRate,
    required this.timesUsed,
    required this.avgRiskReward,
  });

  final String name;
  final double winRate; // 0-100
  final int timesUsed;
  final double avgRiskReward;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'winRate': winRate,
        'timesUsed': timesUsed,
        'avgRiskReward': avgRiskReward,
      };
}

String _string(Object? value) => value?.toString() ?? '';

double _number(Object? value) {
  final result = value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');
  if (result == null || !result.isFinite) {
    throw FormatException('Expected a finite number, got $value');
  }
  return result;
}

double? _optionalNumber(Object? value) => value == null ? null : _number(value);

int _integer(Object? value) {
  final result =
      value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
  if (result == null) throw FormatException('Expected an integer, got $value');
  return result;
}

DateTime _dateTime(Object? value) {
  if (value is DateTime) return value.toUtc();
  if (value is num) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true);
  }
  final parsed = DateTime.tryParse(value?.toString() ?? '');
  if (parsed == null) {
    throw FormatException('Expected a valid date/time, got $value');
  }
  return parsed.toUtc();
}

DateTime? _optionalDateTime(Object? value) =>
    value == null ? null : _dateTime(value);

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  throw FormatException('Expected a JSON object, got ${value.runtimeType}');
}

List<double> _doubleList(Object? value) =>
    value is List ? value.map(_number).toList() : const <double>[];

List<T> _objectList<T>(Object? value, T Function(Map<String, dynamic>) parse) =>
    value is List ? value.map((item) => parse(_asMap(item))).toList() : <T>[];

Map<int, double> _intDoubleMap(Object? value) {
  if (value is! Map) return const <int, double>{};
  return value
      .map((key, item) => MapEntry(int.parse(key.toString()), _number(item)));
}

Map<String, double?> _stringNullableDoubleMap(Object? value) {
  if (value is! Map) return const <String, double?>{};
  return value
      .map((key, item) => MapEntry(key.toString(), _optionalNumber(item)));
}

/// Convenience JSON encoding for persistence and transport.
String encodeModelJson(Object model) {
  if (model is Candle) return jsonEncode(model.toJson());
  if (model is MarketSnapshot) return jsonEncode(model.toJson());
  if (model is TradePlan) return jsonEncode(model.toJson());
  if (model is AnalysisRecord) return jsonEncode(model.toJson());
  if (model is NewsItem) return jsonEncode(model.toJson());
  if (model is WatchedTrade) return jsonEncode(model.toJson());
  if (model is PlaybookStat) return jsonEncode(model.toJson());
  throw ArgumentError.value(model, 'model', 'Unsupported model type');
}
