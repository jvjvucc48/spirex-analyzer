import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import 'trade_validator.dart';

/// Original Spirex prompt and response contract, with robust transport parsing.
/// Text requests intentionally send `messages[0].content` as a String, matching
/// the original extracted application code and its Supabase Edge Function.
class AiService {
  AiService({http.Client? client, this.model = defaultAiModel})
      : _client = client ?? http.Client();

  final http.Client _client;
  final TradeValidator _validator = const TradeValidator();
  String model;

  static const String override = '''
STRICT INSTRUCTIONS:
You are a data-driven technical analyst engine.
Do NOT greet. Do NOT introduce yourself. Do NOT ask questions.
Do NOT say "أنا سبايركس" or "أهلاً" or "كيف أساعدك".
Output ONLY the markdown format below, in Arabic.
If the format is not followed, the response is rejected.
''';

  static const String rules = '''
## قواعد الدخول — We enter when:
1. Trend and momentum agree across at least 2 of 3 timeframes (1h / 4h / 1d).
2. Price is at or near a confirmed zone: support/resistance, Fair Value Gap (FVG), or order block.
3. RSI is NOT extreme in the direction of the trade — never BUY at RSI > 70, never SELL at RSI < 30.
4. Volume confirms only when the supplied data includes a valid historical baseline; otherwise mark it unavailable.
5. Check major economic events only when an economic calendar is included in DATA; otherwise state that event risk is unavailable.
6. R:R >= 1:2. Never enter a 1:0.5 trade.

## وقف الخسارة — Stop loss
- Placed beyond the invalidation zone (below support for BUY, above resistance for SELL).
- Distance = max(ATR × 1.5, 0.5% of entry price).
- Must never exceed 2% of entry price for standard preset, 0.5% for expert preset.

## الأهداف — Take profit
- TP1 = entry + (entry − stop) × 2.0 for BUY; reverse the direction for SELL.
- TP2 = entry + (entry − stop) × 3.0 for BUY; reverse the direction for SELL.
- If a strong resistance/support sits between entry and TP1, use that level instead, but never violate the minimum R:R rule.

## حجم المركز — Position sizing
- risk_per_trade = balance × risk_pct (default 1%, max 2%, expert 0.5%).
- lot = risk_per_trade / |entry − stop|.
- Do not invent account balance or position size when it is not supplied.

## قاعدة ما قبل الأخبار — Pre-news rule
- Before a major release (NFP, CPI, FOMC), risk capped at 0.5% regardless of preset, when calendar data is available.

## المفاهيم المرجعية — Reference concepts
- Fair Value Gap (FVG) — describe only gaps supported by supplied candles.
- Smart Money (ICT) — order blocks, liquidity sweeps, imbalance.
- Playbook — a named repeating setup: "Breakout retest", "Liquidity grab", "FVG fill", "Order block bounce".
''';

  static const String outputFormat = '''
## القراءة السريعة
(سطران فقط عن حالة السوق)

## القرار
**BUY** أو **SELL** أو **WAIT**

## التصنيف
**A** أو **B**

## الصفقة
- الدخول: X - Y
- الوقف: Z
- الهدف 1: A
- الهدف 2: B
- R:R: C

## الثقة
**HIGH** أو **MEDIUM** أو **LOW**

## المنطق
- نقطة واحدة كل سطر
- نقطة ثانية

## Playbook
(اسم النمط إن وُجد، وإلا اكتب: لا يوجد نمط محدد)

## إبطال الفكرة
(سطر واحد: الشرط الذي يلغي الخطة)

## الخلاصة
(سطر واحد فقط)
''';

  static const String outputFormatWait = '''
## القراءة السريعة
(سطران فقط عن حالة السوق)

## القرار
**WAIT**

## سبب الانتظار
(سطر واحد يوضح ما المفقود)

## الثقة
**HIGH** أو **MEDIUM** أو **LOW**

## المنطق
- نقطة واحدة
- نقطة ثانية

## الخلاصة
(سطر واحد)
''';

  static const List<String> _personaLeakPhrases = [
    'أنا سبايركس', 'أهلاً بك', 'أهلاً وسهلاً', 'كيف أقدر أساعدك',
    'كيف أساعدك', 'وش تبي نبدأ', 'مرحباً', 'حياك',
  ];

  String buildPrompt(String snapshot, {bool proMode = false}) => '''
$override
$rules
TASK: analyze the supplied market data and produce a trade plan.
Risk preset: ${proMode ? '0.5% (expert)' : '1% (standard)'}.
Produce the trade plan in the exact Arabic markdown format below.
If the evidence is insufficient, choose WAIT and use the WAIT format.
For BUY or SELL, use this format:
$outputFormat
For WAIT, omit the trade levels and use this format instead:
$outputFormatWait
Do not invent indicators, candle data, volume history, liquidity zones, or news.
DATA:
$snapshot
''';

  Future<Map<String, dynamic>> analyze(String content,
      {bool proMode = false}) async {
    if (content.trim().isEmpty) {
      throw const AiServiceException('بيانات السوق فارغة؛ لا يمكن إجراء التحليل.');
    }
    return _request(buildPrompt(content.trim(), proMode: proMode),
        proMode: proMode);
  }

  Future<Map<String, dynamic>> analyzeChartImage({
    required String instruction,
    required String base64DataUrl,
  }) async {
    final prompt = buildPrompt(
      '$instruction\n\nالصورة مرفقة للتحليل البصري. لا تستنتج أسعارًا غير واضحة.',
    );
    return _request(prompt, imageDataUrl: base64DataUrl);
  }

  Future<Map<String, dynamic>> _request(String prompt,
      {bool proMode = false, String? imageDataUrl}) async {
    Object? lastError;
    var rejected = false;
    var requestPrompt = prompt;
    const maxAttempts = 3;

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      }
      try {
        // Keep the original app's string content contract for normal analysis.
        // Multimodal content is used only when a chart image is explicitly sent.
        final Object messageContent = imageDataUrl == null
            ? requestPrompt
            : <Map<String, dynamic>>[
                {'type': 'text', 'text': requestPrompt},
                {
                  'type': 'image_url',
                  'image_url': {'url': imageDataUrl},
                },
              ];

        final response = await _client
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
                  {'role': 'user', 'content': messageContent},
                ],
              }),
            )
            .timeout(const Duration(seconds: 90));

        if (response.statusCode == 429 || response.statusCode >= 500) {
          lastError = 'HTTP ${response.statusCode}: ${_safeBody(response.body)}';
          if (attempt < maxAttempts - 1) continue;
          break;
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw AiServiceException(
            'فشل طلب التحليل (HTTP ${response.statusCode}).',
            cause: _safeBody(response.body),
            imageRejected: imageDataUrl != null,
          );
        }

        final raw = _extractText(response.body);
        if (raw.trim().isEmpty) {
          lastError = 'HTTP ${response.statusCode}: response body did not contain a recognized non-empty reply. ${_safeBody(response.body)}';
          continue;
        }

        if (_hasPersonaLeak(raw) && attempt < maxAttempts - 1) {
          rejected = true;
          requestPrompt = 'YOUR PREVIOUS REPLY WAS REJECTED because it contained conversational filler.\n'
              'Output ONLY the exact Arabic markdown contract. Do not greet or introduce yourself.\n\n$prompt';
          continue;
        }

        final plan = _parsePlan(raw);
        final validation = _validator.validate(
          plan,
          maxStopDistancePct: proMode ? 0.5 : 2.0,
        );
        if (!validation.valid) {
          throw AiServiceException(
            'رفض مدقق الصفقات النتيجة: ${validation.errors.join('؛ ')}',
            cause: {'validationErrors': validation.errors, 'response': raw},
          );
        }
        return {
          ...plan,
          if (validation.riskReward != null)
            'riskReward': '1:${validation.riskReward!.toStringAsFixed(2)}',
          'computedRiskReward': validation.riskReward,
          'rawMarkdown': raw,
          'validated': true,
        };
      } on AiServiceException {
        rethrow;
      } on TimeoutException catch (error) {
        lastError = error;
        if (attempt == maxAttempts - 1) {
          throw AiServiceException('انتهت مهلة الاتصال بخدمة التحليل.', cause: error);
        }
      } catch (error) {
        lastError = error;
        if (attempt == maxAttempts - 1) break;
      }
    }

    final detail = lastError?.toString() ?? '';
    final message = rejected
        ? 'رُفضت الإجابة لعدم الالتزام بتنسيق Spirex الأصلي.'
        : detail.contains('HTTP 429')
            ? 'خدمة الذكاء الاصطناعي وصلت إلى حد الطلبات (429).'
            : detail.contains('HTTP 5')
                ? 'خادم الذكاء الاصطناعي يواجه عطلًا مؤقتًا.'
                : detail.contains('response body did not contain')
                    ? 'استجابة الخادم لا تحتوي على نص تحليل معروف. ${detail.length > 240 ? detail.substring(0, 240) : detail}'
                    : 'تعذر الحصول على تحليل صالح بعد $maxAttempts محاولات.';
    throw AiServiceException(message, cause: lastError);
  }

  String _safeBody(String body) =>
      body.length > 1000 ? '${body.substring(0, 1000)}…' : body;

  /// Supports the original `{reply: "..."}` response and common
  /// OpenAI-compatible / Supabase wrapper response shapes.
  String _extractText(String body) {
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      return body.trim();
    }
    return _findText(decoded, depth: 0) ?? '';
  }

  String? _findText(dynamic value, {required int depth}) {
    if (depth > 7 || value == null) return null;
    if (value is String) return value.trim().isEmpty ? null : value.trim();
    if (value is List) {
      final parts = <String>[];
      for (final item in value) {
        final found = _findText(item, depth: depth + 1);
        if (found != null) parts.add(found);
      }
      return parts.isEmpty ? null : parts.join('\n');
    }
    if (value is Map) {
      for (final key in const [
        'reply', 'output_text', 'content', 'text', 'response', 'completion',
      ]) {
        final found = _findText(value[key], depth: depth + 1);
        if (found != null) return found;
      }
      final choices = value['choices'];
      if (choices is List && choices.isNotEmpty) {
        final found = _findText(choices.first, depth: depth + 1);
        if (found != null) return found;
      }
      final message = value['message'];
      if (message != null) {
        final found = _findText(message, depth: depth + 1);
        if (found != null) return found;
      }
      for (final key in const ['data', 'result', 'output', 'delta']) {
        final found = _findText(value[key], depth: depth + 1);
        if (found != null) return found;
      }
    }
    return null;
  }

  bool _hasPersonaLeak(String text) {
    final head = text.length > 300 ? text.substring(0, 300) : text;
    return _personaLeakPhrases.any((phrase) => head.contains(phrase)) ||
        RegExp(r'^\s*(?:مرحباً|أهلاً|السلام عليكم|hello|hi\b)',
                caseSensitive: false)
            .hasMatch(head);
  }

  void dispose() => _client.close();

  /// Parses the Arabic markdown contract into structured fields.
  Map<String, dynamic> _parsePlan(String markdown) {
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
        section = _normalizeHeading(heading.group(1)!);
        sections.putIfAbsent(section, () => <String>[]);
        continue;
      }
      if (section != null) {
        sections[section]!.add(line.trim());
      }
    }

    String bodyOf(String key) => (sections[key] ?? const <String>[])
        .where((line) => line.isNotEmpty)
        .join('\n')
        .trim();

    result['decision'] = _parseDecision(bodyOf('القرار'));
    result['grade'] = _parseGrade(bodyOf('التصنيف'));
    result['quickRead'] = _orNull(bodyOf('القراءة السريعة'));
    result['rationale'] = _orNull(bodyOf('المنطق'));
    result['invalidation'] = _orNull(bodyOf('إبطال الفكرة'));
    result['conclusion'] = _orNull(bodyOf('الخلاصة'));
    result['waitReason'] = _orNull(bodyOf('سبب الانتظار'));

    final playbook = bodyOf('playbook');
    if (playbook.isNotEmpty &&
        !playbook.contains('لا يوجد نمط محدد') &&
        !playbook.toLowerCase().contains('no pattern')) {
      result['playbook'] = playbook
          .replaceAll(RegExp(r'^[-*]\s*'), '')
          .replaceAll('**', '')
          .trim();
    }

    result['confidence'] = _parseConfidence(bodyOf('الثقة'));

    for (final line in sections['الصفقة'] ?? const <String>[]) {
      final match = RegExp(r'^[-*]\s*(.+?)\s*:\s*(.+?)\s*$').firstMatch(line);
      if (match == null) continue;
      final label = match.group(1)!.replaceAll('**', '').trim().toLowerCase();
      final value = match.group(2)!.trim();
      switch (label) {
        case 'الدخول':
          final range = value.split(RegExp(r'\s*[-–—]\s*|إلى'));
          final first = _parseNumber(range.first);
          final second = range.length > 1 ? _parseNumber(range[1]) : null;
          if (first != null && second != null && second > first) {
            result['entryLow'] = first;
            result['entryHigh'] = second;
            result['entry'] = (first + second) / 2;
          } else if (first != null) {
            result['entryLow'] = first;
            result['entry'] = first;
          }
          break;
        case 'الوقف':
          result['stopLoss'] = _parseNumber(value);
          break;
        case 'الهدف 1':
          result['target1'] = _parseNumber(value);
          break;
        case 'الهدف 2':
          result['target2'] = _parseNumber(value);
          break;
        case 'r:r':
        case 'r: r':
          result['riskReward'] = value.replaceAll('**', '').trim();
          break;
      }
    }

    // Legacy fallback: old line-oriented format (الاتجاه: ...).
    if (result['decision'] == null) {
      for (final line in lines) {
        final match = RegExp(
                r'^\s*(?:[-*]\s*)?\*{0,2}([^:*]{2,45})\*{0,2}\s*:\s*(.*?)\s*$')
            .firstMatch(line);
        if (match == null) continue;
        final label = match.group(1)!.trim().toLowerCase();
        final value = match.group(2)!.trim();
        if (label.contains('الاتجاه') || label == 'direction') {
          result['decision'] = _parseDecision(value);
        } else if (label.contains('الثقة') || label == 'confidence') {
          result['confidence'] ??= _parseConfidence(value);
        }
      }
    }
    return result;
  }

  String _normalizeHeading(String raw) {
    var heading = raw.replaceAll('**', '').trim();
    const map = {
      'القراءة السريعة': 'القراءة السريعة',
      'القرار': 'القرار',
      'التصنيف': 'التصنيف',
      'الصفقة': 'الصفقة',
      'الثقة': 'الثقة',
      'المنطق': 'المنطق',
      'playbook': 'playbook',
      'إبطال الفكرة': 'إبطال الفكرة',
      'الخلاصة': 'الخلاصة',
      'سبب الانتظار': 'سبب الانتظار',
    };
    final key = heading.toLowerCase();
    for (final entry in map.entries) {
      if (key.contains(entry.key.toLowerCase())) return entry.value;
    }
    return key;
  }

  String? _parseDecision(String raw) {
    final text = raw.replaceAll('**', '').trim().toLowerCase();
    if (text.contains('wait') || text.contains('انتظار') || text.contains('محايد')) {
      return 'WAIT';
    }
    if (text.contains('sell') || text.contains('بيع') || text.contains('هبوط')) {
      return 'SELL';
    }
    if (text.contains('buy') || text.contains('شراء') || text.contains('صعود')) {
      return 'BUY';
    }
    if (text.isEmpty) return null;
    return null;
  }

  String? _parseGrade(String raw) {
    final text = raw.replaceAll('**', '').trim().toUpperCase();
    if (RegExp(r'\bA\b').hasMatch(text)) return 'A';
    if (RegExp(r'\bB\b').hasMatch(text)) return 'B';
    if (text.contains('أ')) return 'A';
    if (text.contains('ب')) return 'B';
    return null;
  }

  String? _parseConfidence(String raw) {
    final text = raw.replaceAll('**', '').trim().toUpperCase();
    if (text.contains('HIGH')) return 'HIGH';
    if (text.contains('MEDIUM')) return 'MEDIUM';
    if (text.contains('LOW')) return 'LOW';
    if (text.contains('عالية') || text.contains('مرتفعة')) return 'HIGH';
    if (text.contains('متوسطة')) return 'MEDIUM';
    if (text.contains('منخفضة')) return 'LOW';
    return null;
  }

  String? _orNull(String text) => text.isEmpty ? null : text;

  /// Parses the first number in a string; accepts Arabic-Indic digits and
  /// thousands separators.
  double? _parseNumber(String value) {
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    final buffer = StringBuffer();
    for (final rune in value.runes) {
      final char = String.fromCharCode(rune);
      final index = arabicDigits.indexOf(char);
      buffer.write(index >= 0 ? index.toString() : char);
    }
    final normalized = buffer
        .toString()
        .replaceAll(',', '')
        .replaceAll('٬', '')
        .replaceAll('،', '');
    final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(normalized);
    if (match == null) return null;
    final parsed = double.tryParse(match.group(0)!);
    return (parsed == null || !parsed.isFinite) ? null : parsed;
  }
}

class AiServiceException implements Exception {
  const AiServiceException(this.message, {this.cause, this.imageRejected = false});
  final String message;
  final Object? cause;
  final bool imageRejected;
  @override
  String toString() => 'AiServiceException: $message${cause == null ? '' : ' ($cause)'}';
}
