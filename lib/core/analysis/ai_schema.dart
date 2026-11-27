import 'dart:convert';

/// Structured contract for the AI layer: one JSON object, fixed keys, no prose.
/// The AI is an interpreter of engine evidence — never the source of numbers.
class AiSchema {
  AiSchema._();

  static const String contract = r'''
{"decision":"BUY|SELL|WAIT",
 "grade":"A|B",
 "confidence":"HIGH|MEDIUM|LOW",
 "entry_low":0,
 "entry_high":0,
 "stop":0,
 "tp1":0,
 "tp2":0,
 "rr":0,
 "quick_read":"...",
 "logic":["...","..."],
 "playbook":"... or null",
 "invalidation":"...",
 "conclusion":"...",
 "wait_reason":"... or null"}
''';

  /// Extracts the first JSON object from the model reply, tolerating code fences
  /// and accidental prose around it.
  static Map<String, dynamic>? extractJson(String raw) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start == -1 || end == -1 || end <= start) return null;
    final candidate = raw.substring(start, end + 1);
    try {
      final decoded = jsonDecode(candidate);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Validates the object and maps it to the app's normalized plan fields.
  /// Returns null when the required keys are missing or malformed.
  static Map<String, dynamic>? toPlan(Map<String, dynamic> json) {
    final decision = json['decision']?.toString().toUpperCase().trim();
    if (decision != 'BUY' && decision != 'SELL' && decision != 'WAIT') {
      return null;
    }
    final grade = _grade(json['grade']);
    final confidence = _confidence(json['confidence']);
    final logic = _textList(json['logic']);
    final rrValue = _num(json['rr']);

    final plan = <String, dynamic>{
      'decision': decision,
      'grade': grade,
      'confidence': confidence,
      'quickRead': _text(json['quick_read']),
      'rationale': logic,
      'playbook': _orNull(json['playbook']),
      'invalidation': _text(json['invalidation']),
      'conclusion': _text(json['conclusion']),
      'waitReason': _orNull(json['wait_reason']),
      'entryLow': _num(json['entry_low']),
      'entryHigh': _num(json['entry_high']),
      'stopLoss': _num(json['stop']),
      'target1': _num(json['tp1']),
      'target2': _num(json['tp2']),
      'riskReward': rrValue == null ? null : '1:${_trim(rrValue)}',
      'rr': rrValue,
    };
    final low = plan['entryLow'] as double?;
    final high = plan['entryHigh'] as double?;
    plan['entry'] = low == null
        ? null
        : (high == null ? low : (low + high) / 2);

    if (decision == 'WAIT' &&
        (plan['waitReason'] == null || (plan['waitReason'] as String).isEmpty)) {
      return null;
    }
    return plan;
  }

  static String? _grade(Object? value) {
    final text = value?.toString().toUpperCase().trim();
    if (text == 'A' || text == 'B') return text;
    return null;
  }

  static String? _confidence(Object? value) {
    final text = value?.toString().toUpperCase().trim();
    if (text == 'HIGH' || text == 'MEDIUM' || text == 'LOW') return text;
    return null;
  }

  static String _text(Object? value) => value?.toString().trim() ?? '';

  static String? _orNull(Object? value) {
    final text = _text(value);
    if (text.isEmpty || text.toLowerCase() == 'null') return null;
    return text;
  }

  static String _textList(Object? value) {
    if (value is List) {
      final lines = value
          .map((item) => item?.toString().trim() ?? '')
          .where((line) => line.isNotEmpty)
          .map((line) => line.startsWith('-') ? line : '- $line')
          .join('\n');
      return lines;
    }
    final text = _text(value);
    return text;
  }

  static double? _num(Object? value) {
    if (value is num) {
      final result = value.toDouble();
      return result.isFinite ? result : null;
    }
    final parsed = double.tryParse(value?.toString() ?? '');
    return parsed == null || !parsed.isFinite ? null : parsed;
  }

  static String _trim(double value) {
    var text = value.toStringAsFixed(2);
    while (text.contains('.') && (text.endsWith('0') || text.endsWith('.'))) {
      text = text.substring(0, text.length - 1);
    }
    return text;
  }
}
