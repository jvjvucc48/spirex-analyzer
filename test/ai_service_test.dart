import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:spirex_analyzer/services/ai_service.dart';

const _waitReply = '''
## القراءة السريعة
السوق متذبذب ولا توجد إشارة مكتملة.

## القرار
**WAIT**

## سبب الانتظار
نحتاج بيانات أكثر قبل اتخاذ قرار.

## الثقة
**MEDIUM**

## المنطق
- الإشارة غير مكتملة

## الخلاصة
الانتظار أكثر أماناً.
''';

void main() {
  test('uses the original text request contract and reads alternate output '
      'when reply is empty', () async {
    late http.Request capturedRequest;
    final client = MockClient((request) async {
      capturedRequest = request;
      return http.Response(
        jsonEncode({'reply': '', 'data': {'output': _waitReply}}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final service = AiService(client: client);
    addTearDown(service.dispose);

    final result = await service.analyze('BTCUSDT market snapshot');
    final payload = jsonDecode(capturedRequest.body) as Map<String, dynamic>;
    final messages = payload['messages'] as List<dynamic>;
    final firstMessage = messages.first as Map<String, dynamic>;

    expect(payload['model'], 'gpt-4o');
    expect(firstMessage['content'], isA<String>());
    expect(result['decision'], 'WAIT');
    expect(result['validated'], isTrue);
  });

  test('reads OpenAI-compatible choices.message.content response', () async {
    final client = MockClient((_) async => http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': _waitReply},
              }
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        ));
    final service = AiService(client: client);
    addTearDown(service.dispose);

    final result = await service.analyze('ETHUSDT market snapshot');

    expect(result['decision'], 'WAIT');
    expect(result['rawMarkdown'], contains('سبب الانتظار'));
    expect(result['validated'], isTrue);
  });
}
