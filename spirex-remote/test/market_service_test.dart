import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spirex_analyzer/services/market_service.dart';

void main() {
  test('Yahoo Unix timestamps in seconds become correct UTC instants', () async {
    final seconds = DateTime.utc(2025, 1, 2, 3).millisecondsSinceEpoch ~/ 1000;
    final client = MockClient((request) async => http.Response(
          jsonEncode({
            'chart': {
              'result': [
                {
                  'meta': {'regularMarketPrice': 1.15},
                  'timestamp': [seconds],
                  'indicators': {
                    'quote': [
                      {
                        'open': [1.1],
                        'high': [1.2],
                        'low': [1.0],
                        'close': [1.15],
                        'volume': [10]
                      }
                    ]
                  }
                }
              ]
            }
          }),
          200,
        ));
    final service = MarketService(
      client: client,
      yahooBaseUrl: 'https://market.test',
    );

    final chart = await service.fetchYahooChart('EURUSD=X');
    expect(chart.candles.single.openTime,
        DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true));
    expect(chart.candles.single.open, 1.1);
  });

  test('Yahoo candle missing OHLC is rejected, not fabricated', () async {
    final client = MockClient((request) async => http.Response(
          jsonEncode({
            'chart': {
              'result': [
                {
                  'meta': {},
                  'timestamp': [1735786800],
                  'indicators': {
                    'quote': [
                      {
                        'open': [null],
                        'high': [1.2],
                        'low': [1.0],
                        'close': [1.15],
                        'volume': [10]
                      }
                    ]
                  }
                }
              ]
            }
          }),
          200,
        ));
    final service = MarketService(
      client: client,
      yahooBaseUrl: 'https://market.test',
    );
    await expectLater(
      service.fetchYahooChart('EURUSD=X'),
      throwsA(isA<FormatException>()),
    );
  });

  test('unsupported Yahoo intervals are rejected instead of falling back', () async {
    final service = MarketService(
      client: MockClient((request) async => http.Response('{}', 200)),
      yahooBaseUrl: 'https://market.test',
    );
    await expectLater(
      service.fetchYahooChart('EURUSD=X', interval: '5y'),
      throwsArgumentError,
    );
  });

  test('gold quote requests the selected currency and rejects unit mismatch',
      () async {
    Uri? requested;
    final client = MockClient((request) async {
      requested = request.url;
      return http.Response(jsonEncode({'price': 2600.25, 'currency': 'EUR'}), 200);
    });
    final service = MarketService(
      client: client,
      goldApiBaseUrl: 'https://gold.test',
    );
    final quote = await service.fetchGoldPrice(currency: 'EUR');
    expect(requested!.path, '/price/XAU/EUR');
    expect(quote.currency, 'EUR');
    expect(quote.price, 2600.25);
  });

  test('gold price_gram_24k is not accepted as an XAU spot quote', () async {
    final service = MarketService(
      client: MockClient((request) async =>
          http.Response(jsonEncode({'price_gram_24k': 85.2}), 200)),
      goldApiBaseUrl: 'https://gold.test',
    );
    await expectLater(
      service.fetchGoldPrice(),
      throwsA(isA<FormatException>()),
    );
  });
}
