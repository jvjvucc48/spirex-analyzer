import 'package:flutter/services.dart';

/// Uses Android's installed system text-to-speech engine. Speech stays on-device.
class TtsService {
  static const MethodChannel _channel =
      MethodChannel('com.spirex.analyzer/tts');

  Future<void> speak(String text) async {
    if (text.trim().isEmpty) throw const TtsException('لا يوجد نص لقراءته.');
    try {
      await _channel.invokeMethod<void>('speak', <String, Object>{'text': text});
    } on PlatformException catch (error) {
      throw TtsException(error.message ?? 'تعذر تشغيل صوت الهاتف.');
    } on MissingPluginException {
      throw const TtsException('محرك الصوت المحلي غير متاح على هذا الجهاز.');
    }
  }

  Future<void> stop() async {
    await _channel.invokeMethod<void>('stop');
  }

  Future<void> dispose() => stop();
}

class TtsException implements Exception {
  const TtsException(this.message);
  final String message;
  @override
  String toString() => message;
}
