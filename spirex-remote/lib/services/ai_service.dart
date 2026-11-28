import 'dart:typed_data';

import '../core/analysis/diagnostics.dart';
import '../engines/analysis/local_plan_engine.dart';
import '../engines/multi_timeframe/mtf_engine.dart';
import '../models.dart';

/// A normalized local result. The legacy name is retained to avoid breaking
/// screens that already depend on this result type; no network call is made.
class AiResult {
  const AiResult({
    required this.plan,
    required this.raw,
    required this.jsonUsed,
  });

  final Map<String, dynamic> plan;
  final String raw;
  final bool jsonUsed;
}

/// Free, deterministic, on-device analysis adapter.
///
/// The previous cloud model call was removed. Numbers are computed from market
/// data by [LocalPlanEngine], and chart images/descriptions are never uploaded.
class AiService {
  AiService({LocalPlanEngine engine = const LocalPlanEngine()})
      : _engine = engine;

  final LocalPlanEngine _engine;

  Future<AiResult> analyzeStructured(
    String evidence, {
    bool proMode = false,
    AnalysisDiagnostics? diagnostics,
    MarketSnapshot? marketSnapshot,
    List<MtfFrame> frames = const <MtfFrame>[],
    String riskPreset = '1%',
  }) async {
    final plan = marketSnapshot == null
        ? _engine.unavailableDescriptionPlan(evidence)
        : _engine.analyze(
            snapshot: marketSnapshot,
            frames: frames,
            riskPreset: riskPreset,
            proMode: proMode,
          );
    diagnostics?.ok(AnalysisStage.planBuild, detail: 'محرك محلي');
    return AiResult(plan: plan, raw: _toMarkdown(plan), jsonUsed: false);
  }

  /// The image stays on-device; a free local image-reading engine is not part
  /// of this release, so it returns a safe WAIT result instead of using a paid
  /// vision endpoint or inventing levels.
  Future<AiResult> analyzeChartImage({
    required String instruction,
    required Uint8List imageBytes,
  }) async {
    final plan = _engine.unavailableImagePlan();
    return AiResult(plan: plan, raw: _toMarkdown(plan), jsonUsed: false);
  }

  Future<AiResult> analyzeDescription(String description) async {
    final plan = _engine.unavailableDescriptionPlan(description);
    return AiResult(plan: plan, raw: _toMarkdown(plan), jsonUsed: false);
  }

  String _toMarkdown(Map<String, dynamic> plan) {
    final decision = plan['decision']?.toString() ?? 'WAIT';
    final buffer = StringBuffer()
      ..writeln('## القراءة السريعة')
      ..writeln(plan['quickRead'] ?? '')
      ..writeln()
      ..writeln('## القرار')
      ..writeln(decision);
    if (decision == 'WAIT') {
      buffer
        ..writeln()
        ..writeln('## سبب الانتظار')
        ..writeln(plan['waitReason'] ?? 'بيانات غير كافية');
    } else {
      buffer
        ..writeln()
        ..writeln('## الصفقة')
        ..writeln('- الدخول: ${plan['entryLow']} - ${plan['entryHigh']}')
        ..writeln('- الوقف: ${plan['stopLoss']}')
        ..writeln('- الهدف 1: ${plan['target1']}')
        ..writeln('- الهدف 2: ${plan['target2']}')
        ..writeln('- R:R: ${plan['riskReward']}');
    }
    buffer
      ..writeln()
      ..writeln('## المنطق')
      ..writeln(plan['rationale'] ?? '')
      ..writeln()
      ..writeln('## الخلاصة')
      ..writeln(plan['conclusion'] ?? '');
    return buffer.toString().trim();
  }
}
