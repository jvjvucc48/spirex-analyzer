import '../../core/analysis/data_quality.dart';
import '../../core/analysis/diagnostics.dart';
import '../../core/analysis/trade_validator.dart';
import '../../core/strings.dart';
import '../../data/repositories/market_data_repository.dart';
import '../../engines/indicators/indicator_engine.dart';
import '../../engines/multi_timeframe/mtf_engine.dart';
import '../../models.dart';
import '../../services/ai_service.dart';
import '../../services/market_service.dart';

/// Final result of one analysis run.
class AnalysisOutcome {
  const AnalysisOutcome({
    required this.ok,
    required this.diagnostics,
    required this.symbol,
    required this.timeframe,
    required this.message,
    this.plan,
    this.price,
    this.change,
    this.candles = const <Candle>[],
    this.snapshot,
  });

  final bool ok;
  final AnalysisDiagnostics diagnostics;
  final String symbol;
  final String timeframe;
  final String message;
  final Map<String, dynamic>? plan;
  final double? price;
  final double? change;
  final List<Candle> candles;
  final String? snapshot;
}

/// Orchestrates the Phase 01/02 pipeline without touching widgets:
/// source selection → data fetch → quality gate → indicators → multi-timeframe
/// → AI (JSON) → arithmetic validation.
class AnalysisService {
  AnalysisService({
    required MarketService market,
    required AiService ai,
    MarketDataRepository? repository,
    this.indicators = const IndicatorEngine(),
    this.mtf = const MtfEngine(),
  })  : _market = market,
        _ai = ai,
        _repository = repository ?? MarketDataRepository(market: market);

  final MarketService _market;
  final AiService _ai;
  final MarketDataRepository _repository;
  final IndicatorEngine indicators;
  final MtfEngine mtf;

  Future<AnalysisOutcome> run({
    required String symbol,
    required String timeframe,
    required String mode,
    required String riskPreset,
  }) async {
    final diagnostics = AnalysisDiagnostics()..begin();
    final upper = symbol.trim().toUpperCase();
    final normalizedMode = mode.trim().toLowerCase();
    final proMode = normalizedMode == 'pro' ||
        normalizedMode == 'strong' ||
        mode == SpirexStrings.modePro;

    try {
      if (!_repository.supports(upper)) {
        throw AnalysisException(AnalysisErrorCode.noValidSetup,
            stage: AnalysisStage.symbol, detail: upper);
      }
      diagnostics.ok(AnalysisStage.symbol, detail: upper);

      final quote = await _repository.quote(upper);
      final candles =
          await _repository.candles(upper, timeframe, limit: 200);
      diagnostics.ok(AnalysisStage.dataFetch,
          detail: '${candles.length} شمعة · ${quote.source}');

      final quality = DataQualityChecker.check(
        candles: candles,
        timeframe: timeframe,
        price: quote.price,
        requireVolume: upper != 'GOLD' && !MarketService.isYahooSymbol(upper),
      );
      if (!quality.valid) {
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

      final snapshot = indicators.snapshot(
        symbol: upper,
        timeframe: timeframe,
        candles: candles,
        quote: quote,
        fearGreed: fearValue,
      );

      final frames = await mtf.analyze(
        repository: _repository,
        symbol: upper,
        timeframe: timeframe,
        baseCandles: candles,
      );
      final alignment = mtf.alignmentOf(frames);
      final dataBlock = indicators.describe(
        symbol: upper,
        timeframe: timeframe,
        snapshot: snapshot,
        quote: quote,
        fearGreedLabel: fearLabel,
        multiTimeframeLines: [...mtf.linesOf(frames), ' ALIGNMENT: $alignment'],
        proMode: proMode,
      );
      diagnostics.ok(AnalysisStage.indicators,
          detail: 'RSI ${snapshot.rsi?.toStringAsFixed(1) ?? 'n/a'} · MTF $alignment');

      final ai = await _ai.analyzeStructured(
        dataBlock,
        proMode: proMode,
        diagnostics: diagnostics,
        marketSnapshot: snapshot,
        frames: frames,
        riskPreset: riskPreset,
      );
      diagnostics.ok(AnalysisStage.localAnalysis, detail: 'محرك محلي مجاني');

      final validation = TradeValidator.validate(
        plan: ai.plan,
        price: quote.price,
        atr: snapshot.atr,
        riskPreset: riskPreset,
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

      return AnalysisOutcome(
        ok: true,
        diagnostics: diagnostics,
        symbol: upper,
        timeframe: timeframe,
        message: '',
        price: quote.price,
        change: quote.changePercent,
        candles: candles,
        snapshot: dataBlock,
        plan: <String, dynamic>{
          ...ai.plan,
          ...validation.plan,
          'rawMarkdown': ai.raw,
          'riskReward': ai.plan['riskReward'] ??
              (validation.computedRr == null
                  ? null
                  : '1:${validation.computedRr!.toStringAsFixed(2)}'),
          'validation': validation.toJson(),
          'multiTimeframe': <String, dynamic>{
            'alignment': alignment,
            'frames': <String, dynamic>{
              for (final frame in frames) frame.timeframe: frame.toJson(),
            },
          },
          'diagnostics': diagnostics.toJson(),
        },
      );
    } on AnalysisException catch (error) {
      if (!diagnostics.failed) {
        diagnostics.fail(error.stage, error.code, detail: error.detail);
      }
      return AnalysisOutcome(
        ok: false,
        diagnostics: diagnostics,
        symbol: upper,
        timeframe: timeframe,
        message: error.userMessage,
      );
    } on MarketServiceException catch (error) {
      diagnostics.fail(AnalysisStage.dataFetch,
          AnalysisErrorCode.dataFetchFailed, detail: error.message);
      return AnalysisOutcome(
        ok: false,
        diagnostics: diagnostics,
        symbol: upper,
        timeframe: timeframe,
        message: AnalysisErrorCode.dataFetchFailed.message,
      );
    } catch (error) {
      diagnostics.fail(AnalysisStage.done, AnalysisErrorCode.unknown,
          detail: '$error');
      return AnalysisOutcome(
        ok: false,
        diagnostics: diagnostics,
        symbol: upper,
        timeframe: timeframe,
        message: AnalysisErrorCode.unknown.message,
      );
    }
  }
}
