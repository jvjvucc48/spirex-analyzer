import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/analysis/data_quality.dart';
import 'core/analysis/diagnostics.dart';
import 'core/analysis/trade_validator.dart';
import 'core/colors.dart';
import 'core/constants.dart';
import 'core/fonts.dart';
import 'core/strings.dart';
import 'models.dart';
import 'services/ai_service.dart';
import 'services/market_service.dart';
import 'services/news_service.dart';
import 'services/notification_service.dart';
import 'services/storage_service.dart';
import 'services/ta_service.dart';
import 'services/tts_service.dart';
import 'services/watch_service.dart';
import 'ui/app_shell.dart';
import 'ui/diagnostics_sheet.dart';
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

  void _showDiagnostics(AnalysisDiagnostics diagnostics, String message) {
    final context = _navigatorKey.currentContext;
    if (context == null) {
      _notify(message);
      return;
    }
    unawaited(showAnalysisDiagnostics(context,
        diagnostics: diagnostics, message: message));
  }

  /// Phase 01 pipeline: symbol → data fetch → data quality → indicators →
  /// AI (JSON) → numeric validation → result. Each failure carries its own code.
  Future<void> _analyze(String symbol, String timeframe, String mode) async {
    final diagnostics = AnalysisDiagnostics()..begin();
    final proMode = mode == SpirexStrings.modePro;
    final upper = symbol.trim().toUpperCase();
    try {
      final known = supportedSymbols.contains(upper) ||
          supportedYahooSymbols.contains(upper);
      if (!known) {
        final error = AnalysisException(AnalysisErrorCode.noValidSetup,
            stage: AnalysisStage.symbol, detail: upper);
        diagnostics.fail(AnalysisStage.symbol, error.code, detail: upper);
        throw error;
      }
      diagnostics.ok(AnalysisStage.symbol, detail: upper);

      if (upper == 'GOLD') {
        diagnostics.fail(AnalysisStage.dataQuality, AnalysisErrorCode.dataInvalid,
            detail: 'الذهب متاح كسعر لحظي فقط — لا شموع');
        throw const AnalysisException(AnalysisErrorCode.dataInvalid,
            stage: AnalysisStage.dataQuality,
            detail: 'Gold candles unavailable (spot only)');
      }

      List<Candle> candles;
      double price;
      double change;
      double? volume24h;
      double high24h;
      double low24h;
      if (MarketService.isYahooSymbol(upper)) {
        final chart = await _market.fetchYahooChart(upper,
            interval: timeframe, range: _yahooRange(timeframe));
        candles = chart.candles;
        price = chart.lastPrice;
        change = chart.changePercent;
        high24h = chart.high;
        low24h = chart.low;
      } else {
        candles = await _market.fetchKlines(upper, timeframe, limit: 200);
        final ticker = await _market.fetchTicker(upper);
        price = ticker.lastPrice;
        change = ticker.priceChangePercent;
        volume24h = ticker.quoteVolume;
        high24h = ticker.highPrice;
        low24h = ticker.lowPrice;
      }
      diagnostics.ok(AnalysisStage.dataFetch,
          detail: '${candles.length} شمعة');

      final quality = DataQualityChecker.check(
        candles: candles,
        timeframe: timeframe,
        price: price,
      );
      if (!quality.valid) {
        diagnostics.fail(AnalysisStage.dataQuality,
            AnalysisErrorCode.dataInvalid,
            detail: quality.issues.join(' · '));
        throw AnalysisException(AnalysisErrorCode.dataInvalid,
            stage: AnalysisStage.dataQuality,
            detail: quality.issues.join(' · '));
      }
      diagnostics.ok(AnalysisStage.dataQuality,
          detail: 'الجودة ${quality.score}/100');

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

      final timeframeLines = <String>[];
      for (final tf in supportedTimeframes) {
        try {
          final tfCandles =
              tf == timeframe ? candles : await _market.fetchKlines(upper, tf, limit: 120);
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

      final recent = candles.sublist(candles.length - 6);
      final candleLines = recent
          .map((candle) =>
              ' O=${candle.open} H=${candle.high} L=${candle.low} C=${candle.close} V=${candle.volume}')
          .join('\n');

      final data = """
SYMBOL: $upper
TIMEFRAME: $timeframe
MODE: ${proMode ? 'strong (PRO engine)' : 'normal'}
PRICE: $price
24H CHANGE: ${change.toStringAsFixed(2)}%
24H HIGH / LOW: $high24h / $low24h
VOLUME 24H: ${volume24h?.toStringAsFixed(2) ?? 'n/a'}
RSI(14): ${snapshot.rsi?.toStringAsFixed(2) ?? 'n/a'}
EMA: ${snapshot.ema.entries.map((entry) => 'EMA${entry.key}=${entry.value.toStringAsFixed(4)}').join(', ')}
MACD: line=${snapshot.macd['macd']?.toStringAsFixed(4) ?? 'n/a'} signal=${snapshot.macd['signal']?.toStringAsFixed(4) ?? 'n/a'} hist=${snapshot.macd['histogram']?.toStringAsFixed(4) ?? 'n/a'}
BOLLINGER: upper=${snapshot.bollinger['upper']?.toStringAsFixed(2) ?? 'n/a'} middle=${snapshot.bollinger['middle']?.toStringAsFixed(2) ?? 'n/a'} lower=${snapshot.bollinger['lower']?.toStringAsFixed(2) ?? 'n/a'}
ATR(14): ${snapshot.atr?.toStringAsFixed(4) ?? 'n/a'}
TREND: ${snapshot.trend ?? 'n/a'}
PIVOT LEVELS: ${snapshot.pivotLevels.map((level) => level.toStringAsFixed(2)).join(', ')}
FEAR_GREED: $fearLabel
MULTI-TIMEFRAME:
${timeframeLines.join('\n')}
CANDLE INTERVAL: $minutes minutes
RECENT CANDLES (oldest → newest):
$candleLines
""";
      diagnostics.ok(AnalysisStage.indicators,
          detail: 'RSI ${snapshot.rsi?.toStringAsFixed(1) ?? 'n/a'} · ATR ${snapshot.atr?.toStringAsFixed(4) ?? 'n/a'}');

      final ai = await _ai.analyzeStructured(data, proMode: proMode);
      diagnostics.ok(AnalysisStage.aiRequest,
          detail: ai.jsonUsed ? 'JSON' : 'markdown');

      final validation = TradeValidator.validate(
        plan: ai.plan,
        price: price,
        atr: snapshot.atr,
        riskPreset: _riskPreset,
      );
      if (validation.valid) {
        diagnostics.ok(AnalysisStage.validation,
            detail: validation.computedRr == null
                ? 'WAIT'
                : 'R:R 1:${validation.computedRr!.toStringAsFixed(2)}');
      } else {
        diagnostics.fail(AnalysisStage.validation,
            AnalysisErrorCode.tradeValidationFailed,
            detail: validation.violations.join(' · '));
      }
      diagnostics.ok(AnalysisStage.done);

      final merged = <String, dynamic>{
        ...ai.plan,
        ...validation.plan,
        'rawMarkdown': ai.raw,
        'riskReward': ai.plan['riskReward'] ??
            (validation.computedRr == null
                ? null
                : '1:${validation.computedRr!.toStringAsFixed(2)}'),
        'validation': validation.toJson(),
        'diagnostics': diagnostics.toJson(),
      };
      await _finishAnalysis(
        plan: merged,
        symbol: upper,
        timeframe: timeframe,
        price: price,
        change: change,
        candles: candles,
        snapshot: data,
      );
    } on AnalysisException catch (error) {
      if (!diagnostics.failed) {
        diagnostics.fail(error.stage, error.code, detail: error.detail);
      }
      _showDiagnostics(diagnostics, error.userMessage);
    } on MarketServiceException catch (error) {
      diagnostics.fail(AnalysisStage.dataFetch,
          AnalysisErrorCode.dataFetchFailed, detail: error.message);
      _showDiagnostics(
          diagnostics, AnalysisErrorCode.dataFetchFailed.message);
    } catch (error) {
      diagnostics.fail(AnalysisStage.done, AnalysisErrorCode.unknown,
          detail: '$error');
      _showDiagnostics(diagnostics, AnalysisErrorCode.unknown.message);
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
  }) async {
    final createdAt = DateTime.now().toUtc().toIso8601String();
    final id = '$symbol-${DateTime.now().microsecondsSinceEpoch}';
    final merged = <dynamic, dynamic>{
      ...plan,
      'id': id,
      'symbol': symbol,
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
      'timeframe': timeframe,
      'decision': plan['decision'],
      'grade': plan['grade'],
      'playbook': plan['playbook'],
      'riskReward': plan['riskReward'],
      'entryLow': plan['entryLow'],
      'entryHigh': plan['entryHigh'],
      'entry': plan['entry'],
      'stopLoss': plan['stopLoss'],
      'target1': plan['target1'],
      'target2': plan['target2'],
      'confidence': plan['confidence'],
      'summary': plan['conclusion'] ?? plan['quickRead'],
      'rawMarkdown': plan['rawMarkdown'],
      'validation': plan['validation'],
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
    final ai = await _ai.analyzeChartImage(
      instruction: SpirexStrings.chartPrompt,
      base64DataUrl: dataUrl,
    );
    return <String, dynamic>{
      ...ai.plan,
      'rawMarkdown': ai.raw,
      'symbol': 'CHART',
      'timeframe': '—',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };
  }

  Future<Map<String, dynamic>> _analyzeChartDescription(
      String description) async {
    final ai = await _ai.analyzeStructured(
        'CHART SCREENSHOT DESCRIPTION (text only, no image):\n$description');
    return <String, dynamic>{
      ...ai.plan,
      'rawMarkdown': ai.raw,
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
