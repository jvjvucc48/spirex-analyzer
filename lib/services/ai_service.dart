import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/analysis/ai_schema.dart';
import '../core/analysis/diagnostics.dart';
import '../core/constants.dart';

/// Result of one AI call: normalized plan fields plus the raw reply.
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

/// Calls the Spirex Supabase Edge Function.
///
/// The model is an interpreter, not a calculator: the prompt carries the exact
/// trade rules extracted from the real app plus a strict JSON contract, and the
/// caller validates every number locally with [TradeValidator].
class AiService {
  AiService({http.Client? client, this.model = defaultAiModel})
      : _client = client ?? http.Client();

  final http.Client _client;
  String model;

  static const _rulesBlock = '''
## Entry rules — "We enter when:"
1. Trend and momentum agree across ≥ 2 of 3 timeframes (1h / 4h / 1d)
2. Price is at or near a confirmed zone: support/resistance, fair value gap (FVG), or order block
3. RSI is NOT extreme in the direction of the trade (no BUY at RSI > 70, no SELL at RSI < 30)
4. Volume confirms — 24h volume is not in the bottom 20% of last 30 days
5. No major economic event on the affected asset within the next 30 minutes
6. R:R ≥ 1:2 (never enter a 1:0.5 trade)

## Stop loss
- Beyond the invalidation zone (below support for BUY, above resistance for SELL)
- Distance = max(ATR × 1.5, 0.5% of entry price)
- Never exceed 2% of entry (0.5% for the expert preset)

## Take profit
- TP1 = entry + (entry − stop) × 2.0
- TP2 = entry + (entry − stop) × 3.0
- A strong level between entry and TP1 replaces TP1

## Sizing
- risk_per_trade = balance × risk_pct (default 1%, max 2%, expert 0.5%)
- lot = risk_per_trade / |entry − stop|

## Pre-news rule
- Before NFP / CPI / FOMC the risk is capped at 0.5% regardless of preset

## Concepts to reference when present
- Fair Value Gap (FVG), Smart Money (ICT), Playbook, Streak
''';

  static const _jsonRules = '''
OUTPUT FORMAT — CRITICAL:
Return EXACTLY one JSON object and nothing else.
No markdown, no code fences, no greeting, no explanation outside the object.
All prices must be plain numbers (no commas, no symbols).
If the evidence is insufficient, set "decision":"WAIT" and explain in "wait_reason".
''';

  static const _rejectPrefix =
      'YOUR PREVIOUS REPLY WAS REJECTED. Follow the JSON contract exactly.';

  static const _personaLeakPhrases = [
    'أنا سبايركس',
    'أهلاً بك',
    'أهلاً وسهلاً',
    'كيف أقدر',
    'وش تبي',
  ];

  String buildPrompt(String snapshot, {bool proMode = false}) => '''
STRICT INSTRUCTIONS:
You are a data-driven technical analyst engine.
Do NOT greet. Do NOT introduce yourself. Do NOT ask questions.
Do NOT say "أنا سبايركس" or "أهلاً".
$_jsonRules

Rules you MUST apply:
$_rulesBlock

TASK: interpret the engine evidence below and produce one trade scenario.

JSON CONTRACT (keys and types are mandatory):
${AiSchema.contract}

${proMode ? 'PRO ENGINE: apply the deepest multi-timeframe analysis, ICT concepts and volume confirmation. Do not shorten the reasoning.\n' : ''}EVIDENCE:
$snapshot
''';

  /// Structured analysis: JSON contract first, markdown as a compatibility
  /// fallback, with per-code failures for the diagnostics timeline.
  Future<AiResult> analyzeStructured(
    String snapshot, {
    bool proMode = false,
    AnalysisDiagnostics? diagnostics,
  }) async {
    final raw = await _requestWithRetries(buildPrompt(snapshot, proMode: proMode));

    final json = AiSchema.extractJson(raw);
    final plan = json == null ? null : AiSchema.toPlan(json);
    if (plan != null) {
      diagnostics?.ok(AnalysisStage.aiParse, detail: 'JSON');
      return AiResult(plan: plan, raw: raw, jsonUsed: true);
    }

    // Compatibility: some backends still return the markdown contract.
    final markdownPlan = _parseMarkdownPlan(raw);
    if (markdownPlan['decision'] != null) {
      diagnostics?.ok(AnalysisStage.aiParse, detail: 'Markdown fallback');
      return AiResult(plan: markdownPlan, raw: raw, jsonUsed: false);
    }

    throw const AnalysisException(
      AnalysisErrorCode.aiSchemaInvalid,
      stage: AnalysisStage.aiParse,
      detail: 'JSON and markdown parsing both failed',
    );
  }

  /// Chart-screenshot analysis with the same JSON contract.
  Future<AiResult> analyzeChartImage({
    required String instruction,
    required String base64DataUrl,
  }) async {
    final prompt = '''
STRICT INSTRUCTIONS:
You are a chart-reading engine. Do NOT greet or explain.
$_jsonRules
Read the attached screenshot, identify pattern, trend and key levels, then return one scenario.

JSON CONTRACT:
${AiSchema.contract}

SCREENSHOT INSTRUCTION:
$instruction
''';
    final raw = await _requestWithRetries(prompt,
        imageDataUrl: base64DataUrl);
    final json = AiSchema.extractJson(raw);
    final plan = json == null ? null : AiSchema.toPlan(json);
    if (plan != null) return AiResult(plan: plan, raw: raw, jsonUsed: true);
    final markdownPlan = _parseMarkdownPlan(raw);
    if (markdownPlan['decision'] != null) {
      return AiResult(plan: markdownPlan, raw: raw, jsonUsed: false);
    }
    throw const AnalysisException(
      AnalysisErrorCode.aiSchemaInvalid,
      stage: AnalysisStage.aiParse,
      detail: 'Chart reply was neither JSON nor markdown',
    );
  }

  Future<String> _requestWithRetries(String prompt,
      {String? imageDataUrl}) async {
    Object? lastError;
    AnalysisErrorCode lastCode = AnalysisErrorCode.aiTimeout;
    var currentPrompt = prompt;
    const maxAttempts = 4;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      }
      try {
        final response = await _post(currentPrompt, imageDataUrl);
        if (response.statusCode == 429) {
          throw const AnalysisException(
            AnalysisErrorCode.aiRateLimit,
            stage: AnalysisStage.aiRequest,
          );
        }
        if (response.statusCode >= 500) {
          lastError = 'HTTP ${response.statusCode}';
          lastCode = AnalysisErrorCode.aiRequestFailed;
          continue;
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw AnalysisException(
            AnalysisErrorCode.aiRequestFailed,
            stage: AnalysisStage.aiRequest,
            detail: 'HTTP ${response.statusCode}',
          );
        }
        final raw = _extractText(response.body);
        if (raw.trim().isEmpty) {
          lastError = 'empty response';
          lastCode = AnalysisErrorCode.aiEmptyResponse;
          continue;
        }
        if (_hasPersonaLeak(raw) && attempt < maxAttempts - 1) {
          currentPrompt = '$_rejectPrefix\n\n$prompt';
          continue;
        }
        return raw;
      } on AnalysisException {
        rethrow;
      } on TimeoutException catch (error) {
        lastError = error;
        lastCode = AnalysisErrorCode.aiTimeout;
        if (attempt == maxAttempts - 1) {
          throw const AnalysisException(
            AnalysisErrorCode.aiTimeout,
            stage: AnalysisStage.aiRequest,
            detail: 'timeout',
          );
        }
      } on http.ClientException catch (error) {
        throw AnalysisException(
          AnalysisErrorCode.network,
          stage: AnalysisStage.aiRequest,
          detail: error.message,
        );
      }
    }
    throw AnalysisException(
      lastCode,
      stage: AnalysisStage.aiRequest,
      detail: lastError?.toString(),
    );
  }

  Future<http.Response> _post(String prompt, String? imageDataUrl) {
    final content = <dynamic>[
      {'type': 'text', 'text': prompt},
      if (imageDataUrl != null)
        {
          'type': 'image_url',
          'image_url': {'url': imageDataUrl},
        },
    ];
    return _client
        .post(
          Uri.parse(aiEndpoint),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $supabaseAnonKey',
            'apikey': supabaseAnonKey,
          },
          body: jsonEncode({
            'model': model,
            'messages': [
              {'role': 'user', 'content': content},
            ],
          }),
        )
        .timeout(const Duration(seconds: 90));
  }

  String _extractText(String body) {
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      return body;
    }
    if (decoded is String) return decoded;
    if (decoded is Map) {
      final direct = decoded['reply'] ??
          decoded['content'] ??
          decoded['text'] ??
          decoded['response'];
      if (direct is String) return direct;
      if (direct is List) {
        final parts = direct
            .whereType<Map>()
            .map((part) => part['text']?.toString() ?? '')
            .join('\n');
        if (parts.trim().isNotEmpty) return parts;
      }
      final choices = decoded['choices'];
      if (choices is List && choices.isNotEmpty && choices.first is Map) {
        final message = choices.first['message'];
        if (message is Map && message['content'] is String) {
          return message['content'] as String;
        }
        if (message is Map && message['content'] is List) {
          final parts = (message['content'] as List)
              .whereType<Map>()
              .map((part) => part['text']?.toString() ?? '')
              .join('\n');
          if (parts.trim().isNotEmpty) return parts;
        }
      }
    }
    return body;
  }

  bool _hasPersonaLeak(String text) {
    final normalized = text.trim();
    for (final phrase in _personaLeakPhrases) {
      if (normalized.contains(phrase)) return true;
    }
    return RegExp(r'^\s*(?:مرحباً|أهلاً|السلام عليكم|hello|hi\b)',
            caseSensitive: false)
        .hasMatch(normalized);
  }

  /// Legacy markdown parser kept as a compatibility fallback only.
  Map<String, dynamic> _parseMarkdownPlan(String markdown) {
    final result = <String, dynamic>{
      'decision': null,
      'grade': null,
      'entryLow': null,
      'entryHigh': null,
      'entry': null,
      'stopLoss': null,
      'target1': null,
      'target2': null,
      'riskReward': null,
      'confidence': null,
      'quickRead': null,
      'rationale': null,
      'playbook': null,
      'invalidation': null,
      'conclusion': null,
      'waitReason': null,
    };
    final lines = markdown.split(RegExp(r'\r?\n'));
    String? section;
    final sections = <String, List<String>>{};
    for (final line in lines) {
      final heading = RegExp(r'^\s*#{2,3}\s+(.+?)\s*$').firstMatch(line);
      if (heading != null) {
        section = heading.group(1)!.replaceAll('**', '').trim();
        sections.putIfAbsent(section, () => <String>[]);
        continue;
      }
      if (section != null) sections[section]!.add(line.trim());
    }
    String body(String name) {
      for (final entry in sections.entries) {
        if (entry.key.contains(name)) {
          return entry.value.where((line) => line.isNotEmpty).join('\n');
        }
      }
      return '';
    }

    final decisionRaw = body('القرار').replaceAll('**', '').trim();
    if (decisionRaw.contains('BUY') || decisionRaw.contains('شراء')) {
      result['decision'] = 'BUY';
    } else if (decisionRaw.contains('SELL') || decisionRaw.contains('بيع')) {
      result['decision'] = 'SELL';
    } else if (decisionRaw.isNotEmpty) {
      result['decision'] = 'WAIT';
      result['waitReason'] = body('سبب الانتظار').isEmpty
          ? 'الشروط غير مكتملة'
          : body('سبب الانتظار');
    }
    final gradeRaw = body('التصنيف').replaceAll('**', '').trim().toUpperCase();
    if (gradeRaw.contains('A')) {
      result['grade'] = 'A';
    } else if (gradeRaw.contains('B')) {
      result['grade'] = 'B';
    }
    final confidenceRaw = body('الثقة').toUpperCase();
    if (confidenceRaw.contains('HIGH')) {
      result['confidence'] = 'HIGH';
    } else if (confidenceRaw.contains('MEDIUM')) {
      result['confidence'] = 'MEDIUM';
    } else if (confidenceRaw.contains('LOW')) {
      result['confidence'] = 'LOW';
    }
    for (final line in sections['الصفقة'] ?? const <String>[]) {
      final match = RegExp(r'^[-*]\s*(.+?)\s*:\s*(.+?)\s*$').firstMatch(line);
      if (match == null) continue;
      final label = match.group(1)!.replaceAll('**', '').trim();
      final value = match.group(2)!.trim();
      if (label.contains('الدخول')) {
        final parts = value.split(RegExp(r'\s*[-–—]\s*'));
        result['entryLow'] = _num(parts.first);
        result['entryHigh'] = parts.length > 1 ? _num(parts[1]) : null;
        result['entry'] = result['entryHigh'] == null
            ? result['entryLow']
            : ((result['entryLow'] as double) +
                    (result['entryHigh'] as double)) /
                2;
      } else if (label.contains('الوقف')) {
        result['stopLoss'] = _num(value);
      } else if (label.contains('الهدف 1')) {
        result['target1'] = _num(value);
      } else if (label.contains('الهدف 2')) {
        result['target2'] = _num(value);
      } else if (label.contains('R:R')) {
        result['riskReward'] = value.replaceAll('**', '').trim();
      }
    }
    result['quickRead'] = body('القراءة السريعة').isEmpty
        ? null
        : body('القراءة السريعة');
    result['rationale'] = body('المنطق').isEmpty ? null : body('المنطق');
    result['playbook'] = body('Playbook').isEmpty ||
            body('Playbook').contains('لا يوجد')
        ? null
        : body('Playbook').replaceAll(RegExp(r'^[-*]\s*'), '').trim();
    result['invalidation'] =
        body('إبطال الفكرة').isEmpty ? null : body('إبطال الفكرة');
    result['conclusion'] = body('الخلاصة').isEmpty ? null : body('الخلاصة');
    return result;
  }

  double? _num(String value) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    final buffer = StringBuffer();
    for (final rune in value.runes) {
      final char = String.fromCharCode(rune);
      final index = arabic.indexOf(char);
      buffer.write(index >= 0 ? index.toString() : char);
    }
    final match =
        RegExp(r'-?\d+(?:\.\d+)?').firstMatch(buffer.toString().replaceAll(',', ''));
    if (match == null) return null;
    final parsed = double.tryParse(match.group(0)!);
    return parsed == null || !parsed.isFinite ? null : parsed;
  }
}
