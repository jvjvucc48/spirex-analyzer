/// Independent diagnostics for the analysis pipeline.
///
/// Every stage reports success or a specific code — no more generic
/// "تعذر الحصول على تحليل صالح" without a reason.
library;

enum AnalysisStage {
  symbol,
  dataFetch,
  dataQuality,
  indicators,
  localAnalysis,
  planBuild,
  validation,
  done,
}

extension AnalysisStageLabel on AnalysisStage {
  String get label => switch (this) {
        AnalysisStage.symbol => 'التحقق من الأصل والإطار',
        AnalysisStage.dataFetch => 'جلب بيانات السوق',
        AnalysisStage.dataQuality => 'فحص جودة البيانات',
        AnalysisStage.indicators => 'حساب المؤشرات',
        AnalysisStage.localAnalysis => 'تشغيل المحرك المحلي المجاني',
        AnalysisStage.planBuild => 'تجهيز بنية الخطة',
        AnalysisStage.validation => 'التحقق الرياضي من الخطة',
        AnalysisStage.done => 'تجهيز النتيجة',
      };
}

enum AnalysisErrorCode {
  dataFetchFailed,
  dataInvalid,
  localEngineFailed,
  localEngineTimeout,
  marketRateLimit,
  emptyAnalysis,
  planFormatInvalid,
  tradeValidationFailed,
  noValidSetup,
  network,
  unknown,
}

extension AnalysisErrorLabel on AnalysisErrorCode {
  String get code => switch (this) {
        AnalysisErrorCode.dataFetchFailed => 'DATA_FETCH_FAILED',
        AnalysisErrorCode.dataInvalid => 'DATA_INVALID',
        AnalysisErrorCode.localEngineFailed => 'LOCAL_ENGINE_FAILED',
        AnalysisErrorCode.localEngineTimeout => 'LOCAL_ENGINE_TIMEOUT',
        AnalysisErrorCode.marketRateLimit => 'MARKET_RATE_LIMIT',
        AnalysisErrorCode.emptyAnalysis => 'EMPTY_ANALYSIS',
        AnalysisErrorCode.planFormatInvalid => 'PLAN_FORMAT_INVALID',
        AnalysisErrorCode.tradeValidationFailed => 'TRADE_VALIDATION_FAILED',
        AnalysisErrorCode.noValidSetup => 'NO_VALID_SETUP',
        AnalysisErrorCode.network => 'NETWORK',
        AnalysisErrorCode.unknown => 'UNKNOWN',
      };

  String get message => switch (this) {
        AnalysisErrorCode.dataFetchFailed =>
          'فشل الاتصال بمصدر البيانات — أعد المحاولة',
        AnalysisErrorCode.dataInvalid =>
          'بيانات السوق غير صالحة أو غير مكتملة — لا توصية',
        AnalysisErrorCode.localEngineFailed =>
          'تعذر تشغيل محرك التحليل المحلي',
        AnalysisErrorCode.localEngineTimeout =>
          'انتهت مهلة معالجة بيانات السوق',
        AnalysisErrorCode.marketRateLimit =>
          'فرض مصدر بيانات السوق حداً مؤقتاً؛ أعد المحاولة لاحقاً',
        AnalysisErrorCode.emptyAnalysis =>
          'لم ينتج المحرك المحلي خطة قابلة للعرض',
        AnalysisErrorCode.planFormatInvalid =>
          'الخطة الناتجة لا تطابق البنية المطلوبة',
        AnalysisErrorCode.tradeValidationFailed =>
          'الخطة المقترحة لم تجتز التحقق الرياضي',
        AnalysisErrorCode.noValidSetup =>
          'لا توجد فرصة مستوفية للشروط حالياً',
        AnalysisErrorCode.network => 'مشكلة شبكة غير متوقعة',
        AnalysisErrorCode.unknown => 'خطأ غير متوقع',
      };
}

class StageRecord {
  const StageRecord({
    required this.stage,
    required this.ok,
    this.detail,
    this.code,
    this.tookMs,
  });

  final AnalysisStage stage;
  final bool ok;
  final String? detail;
  final AnalysisErrorCode? code;
  final int? tookMs;
}

class AnalysisDiagnostics {
  final List<StageRecord> records = <StageRecord>[];
  DateTime? _stageStart;

  List<StageRecord> get timeline => List.unmodifiable(records);

  bool get failed => records.any((record) => !record.ok);

  StageRecord? get firstFailure {
    for (final record in records) {
      if (!record.ok) return record;
    }
    return null;
  }

  void begin() => _stageStart = DateTime.now();

  void ok(AnalysisStage stage, {String? detail}) {
    final took = _stageStart == null
        ? null
        : DateTime.now().difference(_stageStart!).inMilliseconds;
    records.add(StageRecord(stage: stage, ok: true, detail: detail, tookMs: took));
    _stageStart = DateTime.now();
  }

  void fail(AnalysisStage stage, AnalysisErrorCode code, {String? detail}) {
    records.add(StageRecord(
      stage: stage,
      ok: false,
      code: code,
      detail: detail,
    ));
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'failed': failed,
        'records': records
            .map((record) => <String, dynamic>{
                  'stage': record.stage.name,
                  'ok': record.ok,
                  if (record.detail != null) 'detail': record.detail,
                  if (record.code != null) 'code': record.code!.code,
                  if (record.tookMs != null) 'tookMs': record.tookMs,
                })
            .toList(),
      };
}

class AnalysisException implements Exception {
  const AnalysisException(this.code, {required this.stage, this.detail});

  final AnalysisErrorCode code;
  final AnalysisStage stage;
  final String? detail;

  String get userMessage => code.message;

  @override
  String toString() =>
      'AnalysisException(${code.code}) at ${stage.name}${detail == null ? '' : ': $detail'}';
}
