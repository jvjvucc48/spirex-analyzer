import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/analysis/analysis_service.dart';
import 'core/analysis/diagnostics.dart';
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
  final _tts = TtsService();
  final _notifications = NotificationService();
  late final WatchService _watch = WatchService(
    market: _market,
    notifications: _notifications,
  );
  late final AnalysisService _analysisService = AnalysisService(
    market: _market,
    ai: _ai,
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

  void _showDiagnostics(AnalysisDiagnostics diagnostics, String message) {
    final context = _navigatorKey.currentContext;
    if (context == null) {
      _notify(message);
      return;
    }
    unawaited(showAnalysisDiagnostics(context,
        diagnostics: diagnostics, message: message));
  }

  Future<void> _analyze(String symbol, String timeframe, String mode) async {
    final outcome = await _analysisService.run(
      symbol: symbol,
      timeframe: timeframe,
      mode: mode,
      riskPreset: _riskPreset,
    );
    if (!outcome.ok) {
      _showDiagnostics(outcome.diagnostics, outcome.message);
      return;
    }
    await _finishAnalysis(
      plan: outcome.plan ?? const <String, dynamic>{},
      symbol: outcome.symbol,
      timeframe: outcome.timeframe,
      price: outcome.price ?? 0,
      change: outcome.change,
      candles: outcome.candles,
      snapshot: outcome.snapshot ?? '',
    );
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
