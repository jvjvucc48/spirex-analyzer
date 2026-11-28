import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spirex_analyzer/models.dart';
import 'package:spirex_analyzer/services/market_service.dart';
import 'package:spirex_analyzer/services/notification_service.dart';
import 'package:spirex_analyzer/services/watch_service.dart';

class _RecordingNotifications extends NotificationService {
  final List<String> bodies = <String>[];

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    bodies.add(body);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('entry alerts once, target one keeps watching, target two completes',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    var price = 100.0;
    final client = MockClient((request) async => http.Response(
          jsonEncode({
            'symbol': 'BTCUSDT',
            'lastPrice': '$price',
            'priceChangePercent': '0.5',
            'highPrice': '110',
            'lowPrice': '90',
            'volume': '1000',
            'quoteVolume': '100000'
          }),
          200,
        ));
    final notifications = _RecordingNotifications();
    final service = WatchService(
      market: MarketService(client: client),
      notifications: notifications,
      checkInterval: const Duration(milliseconds: 20),
    );
    await service.add(WatchedTrade(
      id: 'trade-1',
      symbol: 'BTCUSDT',
      timeframe: '1h',
      createdAt: DateTime.now().toUtc(),
      status: 'watching',
      entryLow: 99,
      entryHigh: 101,
      stopLoss: 95,
      target1: 103,
      target2: 106,
      decision: 'BUY',
    ));
    service.start();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(notifications.bodies.where((body) => body.contains('الدخول')).length, 1);
    expect(service.watched.single.entryTriggered, isTrue);
    expect(service.watched.single.status, 'watching');

    price = 104;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(notifications.bodies.where((body) => body.contains('الهدف 1')).length, 1);
    expect(service.watched.single.status, 'triggered');
    expect(service.watched.single.target1Triggered, isTrue);

    price = 107;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(notifications.bodies.where((body) => body.contains('الهدف 2')).length, 1);
    expect(service.watched.single.status, 'completed');
    service.stop();
  });
}
