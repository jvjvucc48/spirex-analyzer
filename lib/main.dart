import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/colors.dart';
import 'core/constants.dart';
import 'core/fonts.dart';
import 'core/strings.dart';
import 'models.dart';
import 'services/ai_service.dart';
import 'services/market_service.dart';
import 'services/market_structure_service.dart';
import 'services/trade_validator.dart';
import 'services/data_quality_service.dart';
import 'services/market_regime_service.dart';
import 'services/volume_profile_service.dart';
import 'services/news_service.dart';
import 'services/notification_service.dart';
import 'services/storage_service.dart';
import 'services/ta_service.dart';
import 'services/tts_service.dart';
import 'services/watch_service.dart';
import 'ui/app_shell.dart';
import 'ui/screenshot_page.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SpirexApp());
}

class SpirexApp extends StatefulWidget {
  const SpirexApp({super.key});

  @override
  State<SpirexApp> createState() => _SpirexAppState();
}

class _SpirexAppState extends State<SpirexApp> {
  final _storage = StorageService();
  final _market = MarketService();
  final _ai = AiService();
  final _news = NewsService();
  final _ta = const TaService();
  final _structure = const MarketStructureService();
  final _tradeValidator = const TradeValidator();
  final _dataQuality = const DataQualityService();
  final _regime = const MarketRegimeService();
  final _volumeProfile = const VolumeProfileService();
  final _tts = TtsService();
  final _notifications = NotificationService();
  late final WatchService _watch = WatchService(
    market: _market,
    notifications: _notifications,
  );

  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  final _navigatorKey = GlobalKey<NavigatorState>();

  bool _ready = false;
  bool _disclaimerAccepted = false;

  String _themeMode = 'dark';
  String _language = 'ar';
  String _model = defaultAiModel;
  String _voice = 'alloy';
  bool _ttsEnabled = true;
  String _riskPreset = '1%';
  String _marketType = 'spot';

  List<Map<String, dynamic>> _history = <Map<String, dynamic>>[];
  List<Map<dynamic, dynamic>> _newsItems = <Map<dynamic, dynamic>>[];
  List<WatchedTrade> _watched = <WatchedTrade>[];
  Map<dynamic, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _watch.onChanged = (trades) {
      if (mounted) setState(() => _watched = trades);
    };
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      final accepted = await _storage.isDisclaimerAcknowledged();
      final prefs = await _storage.getSettings();
      final history = await _storage.getAnalysisHistory();
      await _watch.load();
      if (!mounted) return;
      setState(() {
        _disclaimerAccepted = accepted;
        _themeMode = prefs['themeMode'] as String? ?? 'dark';
        _language = prefs['language'] as String? ?? 'ar';
        _model = prefs['model'] as String? ?? defaultAiModel;
        _voice = prefs['voice'] as String? ?? 'alloy';
        _ttsEnabled = prefs['tts'] != false;
        _riskPreset = prefs['risk'] as String? ?? '1%';
        _marketType = prefs['marketType'] as String? ?? 'spot';
        _history = history;
        _watched = _watch.watched;
        _ready = true;
      });
      _ai.model = _model;
      unawaited(_notifications.initialize());
      _watch.start();
      unawaited(_loadNews());
    } catch (_) {
      if (mounted) setState(() => _ready = true);
    }
  }

  Future<void> _acceptDisclaimer() async {
    await _storage.setDisclaimerAcknowledged(true);
    unawaited(_notifications.requestPermission());
    if (!mounted) return;
    setState(() => _disclaimerAccepted = true);
    unawaited(_loadNews());
  }

  Future<void> _loadNews() async {
    try {
      final items = await _news.fetchNews();
      if (mounted) {
        setState(() => _newsItems = items.cast<Map<dynamic, dynamic>>());
      }
    } catch (_) {
      if (mounted) setState(() => _newsItems = <Map<dynamic, dynamic>>[]);
    }
  }

  String _yahooRange(String timeframe) => switch (timeframe) {
        '1d' => '1y',
        '4h' => '3mo',
        _ => '1mo',
      };

  /// Analyzes [symbol] on [timeframe] and stores the parsed plan in [_result].
  Future<void> _analyze(String symbol, String timeframe, String mode) async {
    final proMode = mode == SpirexStrings.modePro;
    try {
      final upper = symbol.trim().toUpperCase();
      if (upper == 'GOLD') {
        final chart = await _market.fetchGoldChart(
            interval: timeframe, range: _yahooRange(timeframe));
        final goldQuality = _dataQuality.validate(chart.candles, minimumCandles: 30);
        if (!goldQuality.valid) {
          throw MarketServiceException('بيانات شموع الذهب غير صالحة: ${goldQuality.errors.join('؛ ')}');
        }
        final snapshot = _ta.createSnapshot(
          symbol: 'GOLD', timeframe: timeframe, candles: chart.candles,
          ticker: MarketTickerValues(lastPrice: chart.lastPrice,
            change24h: chart.changePercent),
        );
        final structure = _structure.analyze(chart.candles);
        final goldRecent = chart.candles.length > 120
            ? chart.candles.sublist(chart.candles.length - 120)
            : chart.candles;
        final goldCandleLines = goldRecent.map((c) =>
            'T=${c.openTime.toIso8601String()} O=${c.open} H=${c.high} L=${c.low} C=${c.close} V=${c.volume}').join('\n');
        final data = '''
SYMBOL: GOLD (XAU/USD)
DATA_CAPTURED_AT: ${DateTime.now().toUtc().toIso8601String()}
MARKET: spot reference feed; provider: Yahoo Finance XAUUSD=X
TIMEFRAME: $timeframe
PRICE: ${chart.lastPrice}
CHANGE: ${chart.changePercent.toStringAsFixed(2)}%
RSI(14): ${snapshot.rsi?.toStringAsFixed(2) ?? 'n/a'}
EMA: ${snapshot.ema.entries.map((e) => 'EMA${e.key}=${e.value.toStringAsFixed(4)}').join(', ')}
MACD: ${snapshot.macd}
ATR: ${snapshot.atr}
ADX(14): ${_ta.adx(chart.candles)}
STOCH_RSI: ${_ta.stochasticRsi(chart.candles.map((c) => c.close).toList())}
VWAP: ${_ta.vwap(chart.candles)}
TREND: ${snapshot.trend}
MARKET REGIME: ${_regime.classify(chart.candles).regime}
VOLUME PROFILE: ${_volumeProfile.calculate(chart.candles).toJson()}
RECENT CANDLES (oldest to newest):\n$goldCandleLines\nSTRUCTURE EVENTS: ${structure.map((e) => e.toJson()).toList()}
''';
        await _finishAnalysis(
          plan: await _ai.analyze(data, proMode: proMode),
          symbol: 'GOLD', timeframe: timeframe, price: chart.lastPrice,
          change: chart.changePercent, candles: chart.candles, snapshot: data,
          maxStopDistancePct: proMode ? 0.5 : 2.0,
        );
        return;
      }

      List<Candle> candles;
      double price;
      double change;
      double? volume24h;
      double high24h;
      double low24h;
      Map<String, double?> futuresContext = const {};
      if (MarketService.isYahooSymbol(upper)) {
        final chart = await _market.fetchYahooChart(upper,
            interval: timeframe, range: _yahooRange(timeframe));
        candles = chart.candles;
        price = chart.lastPrice;
        change = chart.changePercent;
        high24h = chart.high;
        low24h = chart.low;
      } else {
        final ticker = _marketType == 'futures'
            ? await _market.fetchFuturesTicker(upper)
            : await _market.fetchTicker(upper);
        candles = _marketType == 'futures'
            ? await _market.fetchFuturesKlines(upper, timeframe, limit: 200)
            : await _market.fetchKlines(upper, timeframe, limit: 200);
        price = ticker.lastPrice;
        change = ticker.priceChangePercent;
        volume24h = ticker.quoteVolume;
        if (_marketType == 'futures') {
          try {
            futuresContext = await _market.fetchFuturesContext(upper);
          } catch (_) {
            // Funding and open interest are optional context, not blockers.
          }
        }
        high24h = ticker.highPrice;
        low24h = ticker.lowPrice;
      }
      final quality = _dataQuality.validate(candles, minimumCandles: 30);
      if (!quality.valid) {
        _notify('بيانات السوق غير صالحة: ${quality.errors.join('؛ ')}');
        return;
      }

      double? fearValue;
      var fearLabel = '—';
      try {
        final fear = await _market.fetchFearGreedIndex();
        fearValue = fear.value.toDouble();
        fearLabel = '${fear.value}/100 (${fear.classification})';
      } catch (_) {
        // Fear & Greed is optional context.
      }

      final minutes = _timeframeMinutes(timeframe);
      final snapshotCandles = candles.length > 120
          ? candles.sublist(candles.length - 120)
          : candles;
      final snapshot = _ta.createSnapshot(
        symbol: upper,
        timeframe: timeframe,
        candles: snapshotCandles,
        ticker: MarketTickerValues(
          lastPrice: price,
          change24h: change,
          volume24h: volume24h,
        ),
        fearGreedIndex: fearValue,
      );

      // Multi-timeframe context (15m / 1h / 4h / 1d).
      final timeframeLines = <String>[];
      for (final tf in supportedTimeframes) {
        try {
          final tfCandles = tf == timeframe
              ? candles
              : MarketService.isYahooSymbol(upper)
                  ? await _market.fetchYahooChart(upper, interval: tf, range: _yahooRange(tf)).then((chart) => chart.candles)
                  : _marketType == 'futures'
                      ? await _market.fetchFuturesKlines(upper, tf, limit: 120)
                      : await _market.fetchKlines(upper, tf, limit: 120);
          final closes =
              tfCandles.map((candle) => candle.close).toList(growable: false);
          final rsi = _ta.rsi(closes, 14);
          final trend = _ta.trend(closes);
          timeframeLines.add(
              ' $tf: trend=$trend RSI=${rsi == null ? 'n/a' : rsi.toStringAsFixed(1)}');
        } catch (_) {
          timeframeLines.add(' $tf: unavailable');
        }
      }

      final recent = candles.length > 120
          ? candles.sublist(candles.length - 120)
          : candles;
      final candleLines = recent
          .map((candle) =>
              ' T=${candle.openTime.toIso8601String()} O=${candle.open} H=${candle.high} L=${candle.low} C=${candle.close} V=${candle.volume}')
          .join('\n');

      final data = '''
SYMBOL: $upper
DATA_CAPTURED_AT: ${DateTime.now().toUtc().toIso8601String()}
MARKET: ${MarketService.isYahooSymbol(upper) ? 'forex_or_index' : _marketType}
TIMEFRAME: $timeframe
MODE: ${proMode ? 'strong (PRO engine)' : 'normal'}
PRICE: $price
24H CHANGE: ${change.toStringAsFixed(2)}%
24H HIGH / LOW: $high24h / $low24h
VOLUME 24H: ${volume24h?.toStringAsFixed(2) ?? 'n/a'}
FUNDING RATE: ${futuresContext['fundingRate'] ?? 'n/a'}
OPEN INTEREST: ${futuresContext['openInterest'] ?? 'n/a'}
RSI(14): ${snapshot.rsi?.toStringAsFixed(2) ?? 'n/a'}
EMA: ${snapshot.ema.entries.map((entry) => 'EMA${entry.key}=${entry.value.toStringAsFixed(4)}').join(', ')}
MACD: line=${snapshot.macd['macd']?.toStringAsFixed(4) ?? 'n/a'} signal=${snapshot.macd['signal']?.toStringAsFixed(4) ?? 'n/a'} hist=${snapshot.macd['histogram']?.toStringAsFixed(4) ?? 'n/a'}
BOLLINGER: upper=${snapshot.bollinger['upper']?.toStringAsFixed(2) ?? 'n/a'} middle=${snapshot.bollinger['middle']?.toStringAsFixed(2) ?? 'n/a'} lower=${snapshot.bollinger['lower']?.toStringAsFixed(2) ?? 'n/a'}
ATR(14): ${snapshot.atr?.toStringAsFixed(4) ?? 'n/a'}
ADX(14): ${_ta.adx(snapshotCandles)?.toStringAsFixed(2) ?? 'n/a'}
STOCH_RSI: ${_ta.stochasticRsi(snapshotCandles.map((c) => c.close).toList())?.toStringAsFixed(2) ?? 'n/a'}
VWAP: ${_ta.vwap(snapshotCandles)?.toStringAsFixed(4) ?? 'n/a'}
VOLUME_SMA20: ${_ta.volumeSma(snapshotCandles)?.toStringAsFixed(2) ?? 'n/a'}
TREND: ${snapshot.trend ?? 'n/a'}
PIVOT LEVELS: ${snapshot.pivotLevels.map((level) => level.toStringAsFixed(2)).join(', ')}
FEAR_GREED: $fearLabel
MULTI-TIMEFRAME:
${timeframeLines.join('\n')}
CANDLE INTERVAL: $minutes minutes
RECENT CANDLES (oldest → newest):
$candleLines
MARKET REGIME: ${_regime.classify(candles).regime}
VOLUME PROFILE: ${_volumeProfile.calculate(candles).toJson()}
MARKET STRUCTURE EVENTS:
${_structure.analyze(candles).map((event) => event.toJson()).toList()}
''';

      final plan = await _ai.analyze(data, proMode: proMode);
      await _finishAnalysis(
        plan: plan,
        symbol: upper,
        timeframe: timeframe,
        price: price,
        change: change,
        candles: candles,
        snapshot: data,
        maxStopDistancePct: proMode ? 0.5 : 2.0,
      );
    } on AiServiceException catch (error) {
      _notify(error.message);
    } on MarketServiceException catch (error) {
      _notify(error.message);
    } catch (error) {
      _notify('فشل التحليل: $error');
    }
  }

  Future<void> _finishAnalysis({
    required Map<String, dynamic> plan,
    required String symbol,
    required String timeframe,
    required double price,
    required double? change,
    required List<Candle> candles,
    required String snapshot,
    double? maxStopDistancePct,
  }) async {
    final validation = _tradeValidator.validate(plan, marketPrice: price,
        maxStopDistancePct: maxStopDistancePct ?? (_riskPreset == '0.5%' ? 0.5 : 2.0));
    if (!validation.valid) {
      _notify('تم رفض التحليل: ${validation.errors.join('؛ ')}');
      return;
    }
    final createdAt = DateTime.now().toUtc().toIso8601String();
    final id = '$symbol-${DateTime.now().microsecondsSinceEpoch}';
    final merged = <dynamic, dynamic>{
      ...plan,
      'id': id,
      'symbol': symbol,
      'market': symbol == 'GOLD' ? 'gold_spot_reference' :
          MarketService.isYahooSymbol(symbol) ? 'forex_or_index' : _marketType,
      'timeframe': timeframe,
      'price': price,
      'change24h': change,
      'createdAt': createdAt,
      'candles': candles,
      'snapshot': snapshot,
    };
    final record = <String, dynamic>{
      'id': id,
      'symbol': symbol,
      'market': symbol == 'GOLD' ? 'gold_spot_reference' :
          MarketService.isYahooSymbol(symbol) ? 'forex_or_index' : _marketType,
      'timeframe': timeframe,
      'decision': plan['decision'],
      'grade': plan['grade'],
      'playbook': plan['playbook'],
      'riskReward': plan['riskReward'],
      'computedRiskReward': validation.riskReward,
      'entryLow': plan['entryLow'],
      'entryHigh': plan['entryHigh'],
      'entry': plan['entry'],
      'stopLoss': plan['stopLoss'],
      'target1': plan['target1'],
      'target2': plan['target2'],
      'confidence': plan['confidence'],
      'summary': plan['conclusion'] ?? plan['quickRead'],
      'rawMarkdown': plan['rawMarkdown'],
      'marketSnapshot': snapshot,
      'price': price,
      'change24h': change,
      'validation': {'valid': true, 'computedRiskReward': validation.riskReward},
      'createdAt': createdAt,
      'savedAt': DateTime.now().toUtc().toIso8601String(),
    };
    try {
      await _storage.saveAnalysis(
          record.map((key, value) => MapEntry(key.toString(), value)));
      final history = await _storage.getAnalysisHistory();
      if (mounted) setState(() => _history = history);
    } catch (_) {
      // History persistence failure must not hide the analysis result.
    }
    if (!mounted) return;
    setState(() => _result = merged);
  }

  int _timeframeMinutes(String timeframe) {
    final match = RegExp(r'^(\d+)([mhd])$').firstMatch(timeframe);
    if (match == null) return 60;
    final value = int.parse(match.group(1)!);
    return switch (match.group(2)) {
      'm' => value,
      'h' => value * 60,
      _ => value * 1440,
    };
  }

  Future<Map<String, dynamic>> _analyzeChartImage(Uint8List bytes) async {
    final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
    final plan = await _ai.analyzeChartImage(
      instruction: SpirexStrings.chartPrompt,
      base64DataUrl: dataUrl,
    );
    return <String, dynamic>{
      ...plan,
      'symbol': 'CHART',
      'timeframe': '—',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };
  }

  Future<Map<String, dynamic>> _analyzeChartDescription(
      String description) async {
    final plan = await _ai.analyze(
        'CHART SCREENSHOT DESCRIPTION (text only, no image):\n$description');
    return <String, dynamic>{
      ...plan,
      'symbol': 'CHART',
      'timeframe': '—',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };
  }

  void _openScreenshot() {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    navigator.push(MaterialPageRoute(
      builder: (_) => ScreenshotPage(
        analyzeImage: _analyzeChartImage,
        analyzeText: _analyzeChartDescription,
      ),
    ));
  }

  Future<void> _markOutcome(String id, bool win) async {
    final updated = _history.map((item) {
      if (item['id']?.toString() == id) {
        return <String, dynamic>{...item, 'win': win};
      }
      return item;
    }).toList(growable: false);
    await _storage.replaceAnalysisHistory(updated);
    if (mounted) setState(() => _history = updated);
    _notify(win ? 'تم تسجيل النتيجة: نجاح' : 'تم تسجيل النتيجة: خسارة');
  }

  Future<void> _clearHistory() async {
    await _storage.clearAnalysisHistory();
    if (mounted) {
      setState(() {
        _history = <Map<String, dynamic>>[];
        _result = null;
      });
    }
    _notify('تم مسح السجل.');
  }

  Future<void> _clearWatchlist() async {
    await _watch.clear();
    _notify('تم مسح قائمة المراقبة.');
  }

  Future<void> _updateSettings(Map<String, dynamic> changes) async {
    final current = await _storage.getSettings();
    current.addAll(changes);
    await _storage.saveSettings(current);
    if (mounted) {
      setState(() {
        if (changes.containsKey('themeMode')) {
          _themeMode = changes['themeMode'] as String? ?? _themeMode;
        }
        if (changes.containsKey('language')) {
          _language = changes['language'] as String? ?? _language;
        }
        if (changes.containsKey('model')) {
          _model = changes['model'] as String? ?? _model;
          _ai.model = _model;
        }
        if (changes.containsKey('voice')) {
          _voice = changes['voice'] as String? ?? _voice;
        }
        if (changes.containsKey('tts')) {
          _ttsEnabled = changes['tts'] != false;
        }
        if (changes.containsKey('risk')) {
          _riskPreset = changes['risk'] as String? ?? _riskPreset;
        }
        if (changes.containsKey('marketType')) {
          _marketType = changes['marketType'] as String? ?? _marketType;
        }
      });
    }
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    _notify('تم نسخ التقرير.');
  }

  void _speak(String text) {
    if (!_ttsEnabled) {
      _notify('الصوت متوقف من الإعدادات.');
      return;
    }
    unawaited(_tts.speak(text, voice: _voice).catchError((Object error) {
      _notify('تعذر تشغيل الصوت: $error');
    }));
  }

  void _notify(String text) => _messengerKey.currentState
      ?.showSnackBar(SnackBar(content: Text(text)));

  @override
  void dispose() {
    _watch.stop();
    _market.close();
    unawaited(_tts.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: _messengerKey,
        navigatorKey: _navigatorKey,
        theme: buildSpirexTheme(dark: false),
        darkTheme: buildSpirexTheme(dark: true),
        themeMode: switch (_themeMode) {
          'light' => ThemeMode.light,
          'system' => ThemeMode.system,
          _ => ThemeMode.dark,
        },
        home: !_ready
            ? const Scaffold(
                backgroundColor: AppColors.bgRoot,
                body: Center(child: CircularProgressIndicator()),
              )
            : !_disclaimerAccepted
                ? _DisclaimerPage(onAccept: _acceptDisclaimer)
                : AppShell(
                    cryptoSymbols: supportedSymbols,
                    yahooSymbols: supportedYahooSymbols,
                    timeframes: supportedTimeframes,
                    market: _market,
                    onAnalyze: _analyze,
                    onCopy: _copy,
                    onSpeak: _speak,
                    onWatch: (trade) => unawaited(_watch.add(trade)),
                    onUnwatch: (id) => unawaited(_watch.remove(id)),
                    watched: _watched,
                    analysisResult: _result,
                    newsItems: _newsItems,
                    onRefreshNews: () => unawaited(_loadNews()),
                    history: _history,
                    onOpenHistoryItem: (item) =>
                        setState(() => _result = item),
                    onMarkOutcome: (id, win) =>
                        unawaited(_markOutcome(id, win)),
                    onClearHistory: () => unawaited(_clearHistory()),
                    onClearWatchlist: () => unawaited(_clearWatchlist()),
                    themeMode: _themeMode,
                    onThemeModeChanged: (value) =>
                        unawaited(_updateSettings({'themeMode': value})),
                    language: _language,
                    onLanguageChanged: (value) =>
                        unawaited(_updateSettings({'language': value})),
                    model: _model,
                    onModelChanged: (value) =>
                        unawaited(_updateSettings({'model': value})),
                    voice: _voice,
                    onVoiceChanged: (value) =>
                        unawaited(_updateSettings({'voice': value})),
                    ttsEnabled: _ttsEnabled,
                    onTtsChanged: (value) =>
                        unawaited(_updateSettings({'tts': value})),
                    riskPreset: _riskPreset,
                    onRiskPresetChanged: (value) =>
                        unawaited(_updateSettings({'risk': value})),
                    marketType: _marketType,
                    onMarketTypeChanged: (value) =>
                        unawaited(_updateSettings({'marketType': value})),
                    onOpenScreenshot: _openScreenshot,
                  ),
      );
}

class _DisclaimerPage extends StatelessWidget {
  const _DisclaimerPage({required this.onAccept});

  final Future<void> Function() onAccept;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.bgRoot,
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AppColors.bgCard,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.borderGreen),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            size: 56, color: AppColors.goldPrimary),
                        const SizedBox(height: 16),
                        Text(
                          'إخلاء مسؤولية',
                          style: TextStyle(
                            fontFamily: AppFonts.cairoBold,
                            fontSize: 22,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'يعرض هذا التطبيق بيانات سوق وتحليلات مولدة آليًا لأغراض معلوماتية وتعليمية فقط. لا تمثل النتائج نصيحة مالية أو توصية بالشراء أو البيع، وقد تكون غير دقيقة أو متأخرة. تداول الأصول الرقمية ينطوي على مخاطر عالية وقد يؤدي إلى خسارة رأس المال بالكامل. تحقق من المعلومات بنفسك ولا تتداول بأموال لا يمكنك تحمل خسارتها.',
                          style: TextStyle(
                            fontFamily: AppFonts.cairoRegular,
                            fontSize: 14,
                            height: 1.6,
                            color: AppColors.textSecondary,
                          ),
                          textDirection: TextDirection.rtl,
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: FilledButton(
                            onPressed: () => onAccept(),
                            child: const Text('أفهم وأوافق على المتابعة'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
