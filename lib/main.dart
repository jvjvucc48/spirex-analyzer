import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/constants.dart';
import 'services/ai_service.dart';
import 'services/market_service.dart';
import 'services/news_service.dart';
import 'services/storage_service.dart';
import 'services/ta_service.dart';
import 'services/tts_service.dart';
import 'ui/app_shell.dart';

void main() => runApp(const SpirexApp());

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
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  bool _dark = false;
  bool _ready = false;
  bool _disclaimerAccepted = false;
  List<Map<dynamic, dynamic>> _markets = [];
  List<Map<dynamic, dynamic>> _newsItems = [];
  List<Map<dynamic, dynamic>> _history = [];
  Map<dynamic, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final accepted = await _storage.isDisclaimerAcknowledged();
      final prefs = await _storage.getSettings();
      final history = await _storage.getAnalysisHistory();
      if (!mounted) return;
      setState(() {
        _disclaimerAccepted = accepted;
        _dark = prefs['dark'] == true;
        _history = history;
        _ready = true;
      });
      if (accepted) {
        unawaited(_loadMarkets());
        unawaited(_loadNews());
      }
    } catch (_) {
      if (mounted) setState(() => _ready = true);
    }
  }

  Future<void> _acceptDisclaimer() async {
    await _storage.setDisclaimerAcknowledged(true);
    if (!mounted) return;
    setState(() => _disclaimerAccepted = true);
    unawaited(_loadMarkets());
    unawaited(_loadNews());
  }

  Future<void> _loadMarkets() async {
    try {
      final symbols =
          supportedSymbols.where((symbol) => symbol != 'GOLD').take(8);
      final rows = await Future.wait(symbols.map((symbol) async {
        final ticker = await _market.fetchTicker(symbol);
        return <dynamic, dynamic>{
          'symbol': ticker.symbol,
          'price': ticker.lastPrice,
          'change24h': ticker.priceChangePercent,
          'volume24h': ticker.quoteVolume
        };
      }));
      final gold = await _market.fetchGoldPrice();
      rows.add({
        'symbol': 'GOLD',
        'price': gold.price,
        'change24h': 0.0,
        'volume24h': '—'
      });
      if (mounted) setState(() => _markets = rows);
    } catch (_) {
      _notify('تعذر تحميل بيانات السوق. تحقق من الاتصال ثم أعد المحاولة.');
    }
  }

  Future<void> _loadNews() async {
    try {
      final items = await _news.fetchNews();
      if (mounted) {
        setState(() => _newsItems = items.cast<Map<dynamic, dynamic>>());
      }
    } catch (_) {
      if (mounted) setState(() => _newsItems = []);
      _notify('تعذر تحميل الأخبار حاليًا.');
    }
  }

  String _symbolForApi(String symbol) =>
      symbol.replaceAll('/', '').replaceAll('-', '').toUpperCase();

  Future<void> _analyze(
      String selectedSymbol, String timeframe, String mode) async {
    final symbol = _symbolForApi(selectedSymbol);
    final interval = const {
          '1 ساعة': '1h',
          '4 ساعات': '4h',
          'يومي': '1d'
        }[timeframe] ??
        timeframe;
    try {
      if (symbol == 'GOLD') {
        final gold = await _market.fetchGoldPrice();
        final prompt = '''STRICT INSTRUCTIONS:
You are a data-driven technical analyst. Do not greet or ask questions. Return a concise Arabic analysis only. Do not invent values. State clearly that only a spot gold quote is available and technical history is unavailable.
ASSET: GOLD (XAU/USD)
SPOT PRICE: ${gold.price} ${gold.currency}
TIMEFRAME: $interval
MODE: $mode
This is educational information, not financial advice.''';
        final plan = await _ai.analyze(prompt);
        final raw = plan['rawMarkdown']?.toString() ?? '';
        if (mounted) {
          setState(() => _result = {
                ...plan,
                'signal': plan['direction'] ?? 'محايد',
                'summary': plan['analysis'] ?? raw,
                'price': gold.price,
                'symbol': 'GOLD',
                'timeframe': interval,
                'snapshot': prompt,
                'createdAt': DateTime.now().toIso8601String(),
              });
        }
        return;
      }
      final candles = await _market.fetchKlines(symbol, interval, limit: 200);
      final ticker = await _market.fetchTicker(symbol);
      final fear = await _market.fetchFearGreedIndex();
      final snapshot = _ta.createSnapshot(
        symbol: symbol,
        timeframe: interval,
        candles: candles,
        ticker: MarketTickerValues(
            lastPrice: ticker.lastPrice,
            change24h: ticker.priceChangePercent,
            volume24h: ticker.quoteVolume),
        fearGreedIndex: fear.value.toDouble(),
      );
      final recent = candles.last;
      final prompt = '''STRICT INSTRUCTIONS:
You are a data-driven technical analysis engine. Do not greet or ask questions. Return only a concise Arabic structured market analysis. This is educational information, not financial advice.

Analyze this data. Do not invent values. Use WAIT/NEUTRAL if evidence is insufficient.
SYMBOL: $symbol | TF: $interval
PRICE: ${ticker.lastPrice} | 24H: ${ticker.priceChangePercent.toStringAsFixed(2)}%
24H H/L: ${ticker.highPrice}/${ticker.lowPrice}
VOL24H: ${ticker.quoteVolume}
RSI(14): ${snapshot.rsi?.toStringAsFixed(2) ?? 'N/A'}
EMA: ${snapshot.ema}
MACD: ${snapshot.macd}
BOLLINGER: ${snapshot.bollinger}
ATR: ${snapshot.atr}
TREND: ${snapshot.trend}
FEAR_GREED: ${fear.value}/100 (${fear.classification})
RECENT OHLCV: O=${recent.open}, H=${recent.high}, L=${recent.low}, C=${recent.close}, V=${recent.volume}
MODE: $mode''';
      var plan = await _ai.analyze(prompt);
      if (mode == 'قوي') {
        final firstPass = plan['rawMarkdown']?.toString() ?? '';
        plan = await _ai.analyze('''$prompt

مراجعة النمط القوي: انتقد التحليل الأول التالي بحثًا عن تناقض أو مبالغة أو مستوى غير مدعوم بالبيانات، ثم ادمج التصحيح في إجابة نهائية واحدة بالتنسيق المطلوب. لا تضف معلومات غير موجودة في اللقطة.
التحليل الأول:
$firstPass''');
      }
      final raw = plan['rawMarkdown']?.toString() ?? '';
      final result = <dynamic, dynamic>{
        ...plan,
        'signal': plan['direction'] ?? 'محايد',
        'summary': plan['analysis'] ?? raw,
        'price': ticker.lastPrice,
        'symbol': symbol,
        'timeframe': interval,
        'snapshot': prompt,
        'createdAt': DateTime.now().toIso8601String(),
        'rawMarkdown': raw,
        'trend': snapshot.trend,
      };
      if (mounted) setState(() => _result = result);
    } catch (error) {
      _notify(
          'تعذر إكمال التحليل: ${error is MarketServiceException ? error.message : error}');
    }
  }

  Future<void> _save(Map<dynamic, dynamic> item) async {
    await _storage.saveAnalysis(
        item.map((key, value) => MapEntry(key.toString(), value)));
    final records = await _storage.getAnalysisHistory();
    if (!mounted) return;
    setState(() => _history = records);
    _notify('تم حفظ التحليل في السجل.');
  }

  Future<void> _updateSettings(Map<String, dynamic> settings) async {
    final current = await _storage.getSettings();
    current.addAll(settings);
    await _storage.saveSettings(current);
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    _notify('تم نسخ الملخص.');
  }

  void _speak(String text) {
    unawaited(_tts.speak(text).catchError((Object error) {
      _notify('تعذر تشغيل الصوت: $error');
    }));
  }

  void _notify(String text) =>
      _messengerKey.currentState?.showSnackBar(SnackBar(content: Text(text)));

  @override
  void dispose() {
    _market.close();
    unawaited(_tts.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: _messengerKey,
        theme: ThemeData(
            colorScheme:
                ColorScheme.fromSeed(seedColor: const Color(0xFF0E7C66)),
            useMaterial3: true),
        darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF0E7C66),
                brightness: Brightness.dark),
            useMaterial3: true),
        themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
        home: !_ready
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : !_disclaimerAccepted
                ? _DisclaimerPage(onAccept: _acceptDisclaimer)
                : AppShell(
                    isDark: _dark,
                    symbols: supportedSymbols,
                    timeframes: supportedTimeframes,
                    modes: const ['عادي', 'قوي'],
                    onAnalyze: (symbol, timeframe, mode) =>
                        unawaited(_analyze(symbol, timeframe, mode)),
                    analysisResult: _result,
                    onCopy: _copy,
                    onSpeak: _speak,
                    onSave: (item) => unawaited(_save(item)),
                    marketItems: _markets,
                    newsItems: _newsItems,
                    historyItems: _history,
                    onLoadMarket: () => unawaited(_loadMarkets()),
                    onLoadNews: () => unawaited(_loadNews()),
                    onOpenHistoryItem: (item) => setState(() => _result = item),
                    onThemeChanged: (value) {
                      setState(() => _dark = value);
                      unawaited(_updateSettings({'dark': value}));
                    },
                    onSettingsChanged: (settings) =>
                        unawaited(_updateSettings(settings)),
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
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.warning_amber_rounded,
                            size: 56, color: Color(0xFFD4AF37)),
                        const SizedBox(height: 16),
                        Text('إخلاء مسؤولية',
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 12),
                        const Text(
                            'يعرض هذا التطبيق بيانات سوق وتحليلات مولدة آليًا لأغراض معلوماتية وتعليمية فقط. لا تمثل النتائج نصيحة مالية أو توصية بالشراء أو البيع، وقد تكون غير دقيقة أو متأخرة. تداول الأصول الرقمية ينطوي على مخاطر عالية وقد يؤدي إلى خسارة رأس المال بالكامل. تحقق من المعلومات بنفسك ولا تتداول بأموال لا يمكنك تحمل خسارتها.'),
                        const SizedBox(height: 20),
                        FilledButton(
                            onPressed: () => onAccept(),
                            child: const Text('أفهم وأوافق على المتابعة')),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
