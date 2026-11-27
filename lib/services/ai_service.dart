import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';

/// Calls the Spirex Supabase Edge Function and normalizes its Markdown output.
class AiService {
  AiService({http.Client? client, this.model = 'gpt-4o'})
      : _client = client ?? http.Client();

  final http.Client _client;
  final String model;

  static const _formatPrompt =
      '''أنت محلل أسواق مالي محايد. حلّل الأصل والبيانات التي يقدمها المستخدم فقط، ولا تختلق أسعاراً أو بيانات. أخرج الإجابة بالعربية وبالتنسيق الصارم التالي، من دون تحية أو مقدمة أو نص خارج الأقسام:
الاتجاه: [صاعد/هابط/محايد]
الدخول: [قيمة أو غير محدد]
وقف الخسارة: [قيمة أو غير محدد]
الهدف 1: [قيمة أو غير محدد]
الهدف 2: [قيمة أو غير محدد]
نسبة المخاطرة إلى العائد: [قيمة أو غير محدد]
الثقة: [0-100 أو غير محدد]
التحليل: [شرح موجز]
المخاطر: [مخاطر موجزة]
هذا تحليل معلوماتي وليس نصيحة استثمارية.''';

  /// Returns normalized plan fields alongside the original Markdown response.
  Future<Map<String, dynamic>> analyze(String content) async {
    if (content.trim().isEmpty) {
      throw const AiServiceException('يجب إدخال محتوى للتحليل.');
    }

    Object? lastError;
    var prompt = '$_formatPrompt\n\n${content.trim()}';
    for (var attempt = 0; attempt < 3; attempt++) {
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
                  {'role': 'user', 'content': prompt},
                ],
              }),
            )
            .timeout(const Duration(seconds: 45));

        if (response.statusCode == 429 || response.statusCode >= 500) {
          lastError = 'HTTP ${response.statusCode}: ${response.body}';
          if (attempt < 2) {
            await Future<void>.delayed(
                Duration(milliseconds: 600 * (1 << attempt)));
            continue;
          }
          throw AiServiceException('تعذر إكمال التحليل بعد إعادة المحاولة.',
              cause: lastError);
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw AiServiceException(
              'فشل طلب التحليل (HTTP ${response.statusCode}).',
              cause: response.body);
        }

        final raw = _extractText(response.body);
        if (raw.trim().isEmpty) {
          throw const AiServiceException('أعاد الخادم استجابة فارغة.');
        }
        if (_hasGreetingDrift(raw) && attempt < 2) {
          lastError = 'The response contained an unsolicited greeting.';
          prompt =
              'YOUR PREVIOUS REPLY WAS REJECTED because it contained conversational filler. Output ONLY the requested Arabic analysis format.\n\n$prompt';
          await Future<void>.delayed(
              Duration(milliseconds: 300 * (attempt + 1)));
          continue;
        }
        return {..._parsePlan(raw), 'rawMarkdown': raw};
      } on AiServiceException {
        rethrow;
      } on TimeoutException catch (error) {
        lastError = error;
        if (attempt == 2) {
          throw AiServiceException('انتهت مهلة الاتصال بخدمة التحليل.',
              cause: error);
        }
        await Future<void>.delayed(
            Duration(milliseconds: 600 * (1 << attempt)));
      } catch (error) {
        throw AiServiceException('تعذر الاتصال بخدمة التحليل.', cause: error);
      }
    }
    throw AiServiceException('تعذر الحصول على تحليل صالح.', cause: lastError);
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
      final choices = decoded['choices'];
      if (choices is List && choices.isNotEmpty && choices.first is Map) {
        final message = choices.first['message'];
        if (message is Map && message['content'] is String) {
          return message['content'] as String;
        }
      }
    }
    return body;
  }

  bool _hasGreetingDrift(String text) =>
      RegExp(r'^\s*(?:مرحباً|أهلاً|السلام عليكم|hello|hi\b)',
              caseSensitive: false)
          .hasMatch(text);

  Map<String, dynamic> _parsePlan(String markdown) {
    final result = <String, dynamic>{
      'direction': null,
      'entry': null,
      'stopLoss': null,
      'target1': null,
      'target2': null,
      'riskReward': null,
      'confidence': null,
      'analysis': null,
      'risks': null,
    };
    final aliases = <String, List<String>>{
      'direction': ['الاتجاه', 'direction', 'trend'],
      'entry': ['الدخول', 'سعر الدخول', 'entry'],
      'stopLoss': ['وقف الخسارة', 'stop loss', 'stop-loss'],
      'target1': ['الهدف 1', 'الهدف الأول', 'target 1', 'target1'],
      'target2': ['الهدف 2', 'الهدف الثاني', 'target 2', 'target2'],
      'riskReward': [
        'نسبة المخاطرة إلى العائد',
        'المخاطرة إلى العائد',
        'risk/reward'
      ],
      'confidence': ['الثقة', 'confidence'],
      'analysis': ['التحليل', 'analysis'],
      'risks': ['المخاطر', 'risks', 'risk'],
    };
    for (final line in markdown.split(RegExp(r'\r?\n'))) {
      final match =
          RegExp(r'^\s*(?:[-*]\s*)?\*{0,2}([^:*]{2,45})\*{0,2}\s*:\s*(.*?)\s*$')
              .firstMatch(line);
      if (match == null) continue;
      final label = match.group(1)!.trim().toLowerCase();
      final value = match.group(2)!.trim();
      for (final entry in aliases.entries) {
        if (entry.value.any((alias) => label == alias.toLowerCase())) {
          result[entry.key] = value.isEmpty ? null : value;
          break;
        }
      }
    }
    return result;
  }
}

class AiServiceException implements Exception {
  const AiServiceException(this.message, {this.cause});
  final String message;
  final Object? cause;

  @override
  String toString() =>
      'AiServiceException: $message${cause == null ? '' : ' ($cause)'}';
}
