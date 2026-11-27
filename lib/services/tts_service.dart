import 'dart:async';
import 'dart:convert';
import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;
import '../core/constants.dart';

class TtsService {
  TtsService({http.Client? client, AudioPlayer? player})
      : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _player = player ?? AudioPlayer();

  final http.Client _client;
  final bool _ownsClient;
  final AudioPlayer _player;

  Future<void> speak(String text, {String voice = 'alloy'}) async {
    if (text.trim().isEmpty) throw const TtsException('لا يوجد نص لقراءته.');
    final response = await _client
        .post(
          Uri.parse(ttsEndpoint),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $supabaseAnonKey',
            'apikey': supabaseAnonKey,
          },
          body: jsonEncode({'text': text, 'voice': voice}),
        )
        .timeout(const Duration(seconds: 45));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TtsException('تعذر إنشاء الصوت (HTTP ${response.statusCode}).');
    }
    if (response.bodyBytes.isEmpty) {
      throw const TtsException('استجابة صوتية فارغة.');
    }
    await _player.stop();
    await _player.play(BytesSource(response.bodyBytes));
  }

  Future<void> stop() => _player.stop();

  Future<void> dispose() async {
    await _player.dispose();
    if (_ownsClient) _client.close();
  }
}

class TtsException implements Exception {
  const TtsException(this.message);
  final String message;
  @override
  String toString() => message;
}
