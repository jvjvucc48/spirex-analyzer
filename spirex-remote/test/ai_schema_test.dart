import 'package:flutter_test/flutter_test.dart';
import 'package:spirex_analyzer/core/analysis/ai_schema.dart';

void main() {
  test('valid JSON maps to normalized plan fields', () {
    const raw = '''
{"decision":"BUY","grade":"A","confidence":"HIGH",
 "entry_low":60740,"entry_high":60900,"stop":59915,
 "tp1":62248,"tp2":63500,"rr":2.5,
 "quick_read":"اتجاه صاعد","logic":["RSI 42","حجم مرتفع"],
 "playbook":"FVG fill","invalidation":"كسر 59500",
 "conclusion":"شراء مع تصحيح","wait_reason":null}
''';
    final json = AiSchema.extractJson(raw);
    expect(json, isNotNull);
    final plan = AiSchema.toPlan(json!);
    expect(plan, isNotNull);
    expect(plan!['decision'], 'BUY');
    expect(plan['grade'], 'A');
    expect(plan['entryLow'], 60740);
    expect(plan['entry'], closeTo(60820, 0.5));
    expect(plan['riskReward'], '1:2.5');
    expect(plan['playbook'], 'FVG fill');
  });

  test('unknown decision is rejected', () {
    final plan = AiSchema.toPlan(<String, dynamic>{'decision': 'HOLD'});
    expect(plan, isNull);
  });

  test('WAIT without a reason is rejected', () {
    final plan = AiSchema.toPlan(<String, dynamic>{
      'decision': 'WAIT',
      'wait_reason': '',
    });
    expect(plan, isNull);
  });

  test('JSON wrapped in prose and code fences is still extracted', () {
    const raw = 'Here you go:\n```json\n{"decision":"WAIT","wait_reason":"بيانات ناقصة"}\n```';
    final json = AiSchema.extractJson(raw);
    expect(json, isNotNull);
    final plan = AiSchema.toPlan(json!);
    expect(plan!['decision'], 'WAIT');
    expect(plan['waitReason'], 'بيانات ناقصة');
  });
}
