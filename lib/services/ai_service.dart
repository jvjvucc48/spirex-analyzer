import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import 'trade_validator.dart';

/// Calls the Spirex Supabase Edge Function and normalizes its Markdown output.
///
/// The prompt embeds the exact trade logic extracted from the real app bundle
/// (entry rules, stop/target math, sizing, pre-news cap, ICT concepts) and the
/// strict Arabic output contract: BUY / SELL / WAIT + grade A / B.
class AiService {
  AiService({http.Client? client, this.model = defaultAiModel})
      : _client = client ?? http.Client();

  final http.Client _client;
  final TradeValidator _validator = const TradeValidator();
  String model;

  static const _rulesBlock = '''
## Entry rules — "We enter when:"
1. Trend and momentum agree across ≥ 2 of 3 timeframes (1h / 4h / 1d)
2. Price is at or near a confirmed zone: support/resistance, fair value gap (FVG), or order block
3. RSI is NOT extreme in the direction of the trade (no BUY at RSI > 70, no SELL at RSI < 30)
4. Evaluate volume only against a supplied historical baseline; if unavailable, mark it UNKNOWN and do not claim confirmation.
5. Evaluate event risk only when a timestamped economic-calendar feed is supplied; otherwise mark it UNKNOWN and never claim that no event is scheduled.
6. R:R ≥ 1:2 (never enter a 1:0.5 trade — "a 1:0.5 trade isn't worth the stress")

## Stop loss
- Placed beyond the invalidation zone (below support for BUY, above resistance for SELL)
- Distance = max(ATR × 1.5, 0.5% of entry price)
- Must never exceed 2% of entry price for the standard engine, 0.5% for the "expert" preset

## Take profit
- TP1 = entry + (entry − stop) × 2.0   (R:R = 1:2, minimum)
- TP2 = entry + (entry − stop) × 3.0   (R:R = 1:3, stretch)
- If a strong resistance/support level sits between entry and TP1, use that level instead

## Sizing (position size calculator uses this)
- risk_per_trade = balance × risk_pct  (default 1%, max 2%, "expert" mode 0.5%)
- lot = risk_per_trade / |entry − stop|

## Event-risk rule
- Apply a 0.5% expert risk cap before major releases only when a timestamped calendar is included in DATA. If no calendar is supplied, mark event risk UNKNOWN; do not invent an event status.

## Concepts the AI must reference when present
- Fair Value Gap (FVG) — describe only gaps detected in supplied candles; do not assume they must fill
- Smart Money (ICT) — order blocks, liquidity sweeps, imbalance
- Playbook — a named repeating setup ("Breakout retest", "Liquidity grab", "FVG fill")
- Streak — count consecutive winning calls; resets on a WAIT or loss
''';

  static const _outputContract = '''
## القراءة السريعة
سطران.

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
**HIGH** / **MEDIUM** / **LOW**

## المنطق
- نقطة 1
- نقطة 2

## Playbook
(اسم النمط إن وُجد، وإلا "لا يوجد نمط محدد")

## إبطال الفكرة
(سطر واحد)

## الخلاصة
(سطر واحد)
''';

  static const _rejectPrefix =
      'YOUR PREVIOUS REPLY WAS REJECTED. Output only markdown.';

  static const _personaLeakPhrases = [
    'أنا سبايركس',
    'أهلاً بك',
    'أهلاً وسهلاً',
    'كيف أقدر',
    'وش تبي',
  ];

  String buildPrompt(String dataSnapshot, {bool proMode = false}) => '''
STRICT INSTRUCTIONS:
You are a data-driven technical analyst engine.
Do NOT greet. Do NOT introduce yourself. Do NOT ask questions.
Do NOT say "أنا سبايركس" or "أهلاً".
Output ONLY the markdown format below, in Arabic.
If format is not followed, response is rejected.

Rules you MUST apply:
$_rulesBlock

DATA INTEGRITY: Use only facts explicitly present in DATA. Never invent order blocks, liquidity, news, volume percentiles, funding, open interest, or candle history. Label missing inputs UNKNOWN. If critical data is missing or contradictory, choose WAIT. Do not claim a probability of profit.

TASK: analyze the market data and produce a trade plan.

$_outputContract

${proMode ? 'PRO ENGINE: apply the deepest multi-timeframe analysis, ICT concepts and volume confirmation. Do not shorten the report.\n' : ''}DATA:
$dataSnapshot
''';

  /// Returns normalized plan fields alongside the original Markdown response.
  Future<Map<String, dynamic>> analyze(String content,
      {bool proMode = false}) async {
    if (content.trim().isEmpty) {
      throw const AiServiceException('يجب إدخال محتوى للتحليل.');
    }
    final prompt = buildPrompt(content.trim(), proMode: proMode);
    return _request([_textMessage(prompt)]);
  }

  /// Chart-screenshot analysis. [base64DataUrl] is a `data:image/...;base64,`
  /// URL. If the backend rejects image content, [AiServiceException.imageRejected]
  /// is set so the caller can fall back to a text description.
  Future<Map<String, dynamic>> analyzeChartImage({
    required String instruction,
    required String base64DataUrl,
  }) async {
    final prompt = buildPrompt(
        '$instruction\n\nقواعد التحليل وطريقة الإخراج مطابقة للمذكور أعلاه.\n'
        'DATA: chart screenshot attached below.');
    return _request([
      _textMessage(prompt),
      {
        'type': 'image_url',
        'image_url': {'url': base64DataUrl},
      },
    ]);
  }

  Map<String, dynamic> _textMessage(String text) =>
      {'type': 'text', 'text': text};

  Future<Map<String, dynamic>> _request(List<Map<String, dynamic>> content) async {
    Object? lastError;
    var rejected = false;
    const maxAttempts = 4; // initial + 3 retries (2s / 4s / 6s backoff)
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      }
      try {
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
                  {'role': 'user', 'content': content},
                ],
              }),
            )
            .timeout(const Duration(seconds: 125));

        if (response.statusCode == 429 || response.statusCode >= 500) {
          lastError = 'HTTP ${response.statusCode}: ${_safeBody(response.body)}';
          if (attempt < maxAttempts - 1) continue;
          break;
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          final imageRejected = content.length > 1;
          throw AiServiceException(
              'فشل طلب التحليل (HTTP ${response.statusCode}).',
              cause: response.body,
              imageRejected: imageRejected);
        }

        final raw = _extractText(response.body);
        if (raw.trim().isEmpty) {
          lastError = 'The server returned an empty response.';
          continue;
        }
        if (_hasPersonaLeak(raw) && attempt < maxAttempts - 1) {
          lastError = 'The response contained a persona leak.';
          rejected = true;
          // Rebuild: the rejection prefix goes in front of the original text part.
          final original =
              (content.isNotEmpty ? content[0]['text'] : null)?.toString() ?? '';
          content = [
            {'type': 'text', 'text': '$_rejectPrefix\n\n$original'},
          ];
          continue;
        }
        final plan = _parsePlan(raw);
        final validation = _validator.validate(plan);
        if (!validation.valid) {
          throw AiServiceException(
            'رفض النظام الخطة لأنها غير صالحة: ${validation.errors.join('؛ ')}',
            cause: {'validationErrors': validation.errors, 'response': raw},
          );
        }
        return {...plan,
          if (validation.riskReward != null) 'riskReward': '1:${validation.riskReward!.toStringAsFixed(2)}',
          'computedRiskReward': validation.riskReward,
          'rawMarkdown': raw, 'validated': true};
      } on AiServiceException {
        rethrow;
      } on TimeoutException catch (error) {
        lastError = error;
        if (attempt == maxAttempts - 1) {
          throw AiServiceException('انتهت مهلة الاتصال بخدمة التحليل.',
              cause: error);
        }
      } catch (error) {
        throw AiServiceException('تعذر الاتصال بخدمة التحليل.', cause: error);
      }
    }
    final detail = lastError?.toString() ?? '';
    final message = rejected
        ? 'رُفضت الإجابة لعدم الالتزام بالتنسيق المطلوب. حاول مرة أخرى.'
        : detail.contains('HTTP 429')
            ? 'خدمة الذكاء الاصطناعي وصلت إلى حد الطلبات (429). حاول لاحقًا.'
            : detail.contains('HTTP 5')
                ? 'خادم الذكاء الاصطناعي يواجه عطلًا مؤقتًا.'
                : detail.contains('empty response')
                    ? 'خدمة الذكاء الاصطناعي أعادت إجابة فارغة.'
                    : 'تعذر الحصول على تحليل صالح بعد $maxAttempts محاولات.';
    throw AiServiceException(message, cause: lastError);
  }

  String _safeBody(String body) =>
      body.length > 1200 ? '${body.substring(0, 1200)}…' : body;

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
      final data = decoded['data'];
      if (data is Map) {
        final nested = _extractText(jsonEncode(data));
        if (nested.trim().isNotEmpty && nested != jsonEncode(data)) return nested;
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
  String toString() =>
      'AiServiceException: $message${cause == null ? '' : ' ($cause)'}';
}
